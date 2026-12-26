@IsTest
private class SalesInteractionTriggerTest {

    private static User createUser(String profileName, String permSetName, String aliasPrefix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String key = aliasPrefix + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'SI', LastName = 'User', Email = key, Username = key,
            Alias = aliasPrefix.left(8), TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US', EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US', ProfileId = p.Id
        );
        insert u;
        if (String.isNotBlank(permSetName)) {
            PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = :permSetName LIMIT 1];
            insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        }
        return u;
    }

    @IsTest
    static void testRepAndManagerSystemRollupAndHealthRecalculation() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'siadm1');
        User rep = createUser('Standard User', 'SalesPilot_Rep', 'sirep');
        User mgr = createUser('Standard User', 'SalesPilot_Manager', 'simgr');

        Lead ld;
        Opportunity opp;
        System.runAs(admin) {
            ld = new Lead(
                LastName = 'RepLead', Company = 'RepCo', OwnerId = rep.Id,
                Budget_Fit__c = 'Unknown', Customer_Interest__c = 'None', Purchase_Timeline__c = 'Unknown'
            );
            insert ld;

            opp = new Opportunity(
                Name = 'RepOpp', StageName = 'Qualification', OwnerId = rep.Id,
                CloseDate = Date.today().addDays(20), Amount = 20000, Probability = 40
            );
            insert opp;
        }

        Test.startTest();
        System.runAs(rep) {
            // Rep lacks Edit FLS on Engagement_Count__c and Last_Activity_Date__c, yet roll-ups must succeed
            insert new Sales_Interaction__c(
                Lead__c = ld.Id, Opportunity__c = opp.Id,
                Interaction_Type__c = 'Call', Interaction_Date__c = Datetime.now(), Outcome__c = 'Positive'
            );
        }
        System.runAs(mgr) {
            insert new Sales_Interaction__c(
                Lead__c = ld.Id, Opportunity__c = opp.Id,
                Interaction_Type__c = 'Demo', Interaction_Date__c = Datetime.now().addDays(1), Outcome__c = 'Positive'
            );
        }
        Test.stopTest();

        System.runAs(admin) {
            Lead refreshedLead = [SELECT Engagement_Count__c, Lead_Score__c FROM Lead WHERE Id = :ld.Id];
            Opportunity refreshedOpp = [SELECT Last_Activity_Date__c, Deal_Health__c FROM Opportunity WHERE Id = :opp.Id];
            System.assertEquals(2, refreshedLead.Engagement_Count__c.intValue(), 'Both Rep and Manager interactions must be counted');
            System.assertEquals(7, refreshedLead.Lead_Score__c.intValue(), '2 interactions must recalculate Lead score to 7');
            System.assertEquals(Date.today().addDays(1), refreshedOpp.Last_Activity_Date__c, 'Latest interaction date must persist');
            System.assertEquals('Healthy', refreshedOpp.Deal_Health__c);
        }
    }

    @IsTest
    static void testCrossUserPrivateOwdAggregationAndDelete() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'siadm2');
        User repA = createUser('Standard User', 'SalesPilot_Rep', 'sirepa');
        User repB = createUser('Standard User', 'SalesPilot_Rep', 'sirepb');

        Lead ld;
        System.runAs(admin) {
            ld = new Lead(LastName = 'SharedLead', Company = 'SharedCo', OwnerId = repA.Id);
            insert ld;
        }

        Sales_Interaction__c intA;
        Sales_Interaction__c intB;

        System.runAs(repA) {
            intA = new Sales_Interaction__c(
                Lead__c = ld.Id, Interaction_Type__c = 'Call',
                Interaction_Date__c = Datetime.now().addDays(-2), Outcome__c = 'Positive'
            );
            insert intA;
        }
        System.runAs(admin) {
            System.assertEquals(1, [SELECT Engagement_Count__c FROM Lead WHERE Id = :ld.Id].Engagement_Count__c.intValue());
        }

        Test.startTest();
        System.runAs(repB) {
            intB = new Sales_Interaction__c(
                Lead__c = ld.Id, Interaction_Type__c = 'Email',
                Interaction_Date__c = Datetime.now(), Outcome__c = 'Neutral'
            );
            insert intB;
        }
        System.runAs(admin) {
            // Under Private OWD, Rep B cannot see intA, yet system roll-up must equal 2
            System.assertEquals(2, [SELECT Engagement_Count__c FROM Lead WHERE Id = :ld.Id].Engagement_Count__c.intValue(), 'Cross-user total must be 2');

            // Delete Rep B's interaction -> total must drop to 1 (NOT 0!)
            delete intB;
            System.assertEquals(1, [SELECT Engagement_Count__c FROM Lead WHERE Id = :ld.Id].Engagement_Count__c.intValue(), 'Deleting Rep B interaction must preserve Rep A count = 1');
        }
        Test.stopTest();
    }

    @IsTest
    static void testReparentingAndUnrelatedUpdateZeroAggregates() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'sirepar');
        System.runAs(admin) {
            Lead leadA = new Lead(LastName = 'LeadA', Company = 'CoA');
            Lead leadB = new Lead(LastName = 'LeadB', Company = 'CoB');
            insert new List<Lead>{ leadA, leadB };

            Opportunity opp = new Opportunity(
                Name = 'DateOpp', StageName = 'Qualification',
                CloseDate = Date.today().addDays(20), Amount = 25000, Probability = 40
            );
            insert opp;

            Datetime earlier = Datetime.now().addDays(-5);
            Datetime latest = Datetime.now();
            Sales_Interaction__c i1 = new Sales_Interaction__c(
                Lead__c = leadA.Id, Opportunity__c = opp.Id,
                Interaction_Type__c = 'Call', Interaction_Date__c = earlier, Outcome__c = 'Positive'
            );
            Sales_Interaction__c i2 = new Sales_Interaction__c(
                Lead__c = leadA.Id, Opportunity__c = opp.Id,
                Interaction_Type__c = 'Demo', Interaction_Date__c = latest, Outcome__c = 'Positive'
            );
            insert new List<Sales_Interaction__c>{ i1, i2 };

            System.assertEquals(2, [SELECT Engagement_Count__c FROM Lead WHERE Id = :leadA.Id].Engagement_Count__c.intValue());
            System.assertEquals(latest.date(), [SELECT Last_Activity_Date__c FROM Opportunity WHERE Id = :opp.Id].Last_Activity_Date__c);

            Test.startTest();
            // Unrelated update (Notes__c only) -> zero SOQL aggregate queries inside trigger
            Integer queriesBefore = Limits.getQueries();
            i1.Notes__c = 'Updated notes only';
            update i1;
            Integer queriesAfter = Limits.getQueries();
            System.assertEquals(queriesBefore, queriesAfter, 'Unrelated update must execute zero aggregate queries');

            // Move i2 from Lead A to Lead B -> both must recalculate
            i2.Lead__c = leadB.Id;
            update i2;
            System.assertEquals(1, [SELECT Engagement_Count__c FROM Lead WHERE Id = :leadA.Id].Engagement_Count__c.intValue());
            System.assertEquals(1, [SELECT Engagement_Count__c FROM Lead WHERE Id = :leadB.Id].Engagement_Count__c.intValue());

            // Delete latest interaction -> Opportunity restores earlier date
            delete i2;
            System.assertEquals(earlier.date(), [SELECT Last_Activity_Date__c FROM Opportunity WHERE Id = :opp.Id].Last_Activity_Date__c);

            // Undelete restores count and latest date
            undelete i2;
            System.assertEquals(1, [SELECT Engagement_Count__c FROM Lead WHERE Id = :leadB.Id].Engagement_Count__c.intValue());
            System.assertEquals(latest.date(), [SELECT Last_Activity_Date__c FROM Opportunity WHERE Id = :opp.Id].Last_Activity_Date__c);
            Test.stopTest();
        }
    }

    @IsTest
    static void testBulk200Interactions() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'siblk');
        System.runAs(admin) {
            Lead ld = new Lead(LastName = 'BulkIntLead', Company = 'BulkIntCo');
            insert ld;

            List<Sales_Interaction__c> batch = new List<Sales_Interaction__c>();
            for (Integer i = 0; i < 200; i++) {
                batch.add(new Sales_Interaction__c(
                    Lead__c = ld.Id,
                    Interaction_Type__c = 'Email',
                    Interaction_Date__c = Datetime.now().addMinutes(-i),
                    Outcome__c = 'Neutral'
                ));
            }

            Test.startTest();
            insert batch;
            Test.stopTest();

            Lead refreshed = [SELECT Engagement_Count__c, Lead_Score__c FROM Lead WHERE Id = :ld.Id];
            System.assertEquals(200, refreshed.Engagement_Count__c.intValue());
            System.assertEquals(20, refreshed.Lead_Score__c.intValue());
        }
    }
}
