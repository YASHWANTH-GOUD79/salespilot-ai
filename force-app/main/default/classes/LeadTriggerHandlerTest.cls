@IsTest
private class LeadTriggerHandlerTest {

    private static User createAdminWithPermSet() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        String key = 'ltrgadm' + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'LTrg', LastName = 'Admin', Email = key, Username = key,
            Alias = 'ltrgadm', TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US', EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US', ProfileId = p.Id
        );
        insert u;
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'SalesPilot_Admin' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }

    @IsTest
    static void testLeadInsertUpdateScoringDuplicatesAndUnrelatedUpdate() {
        User admin = createAdminWithPermSet();
        System.runAs(admin) {
            Lead first = new Lead(
                LastName = 'First', Company = 'TrgCo', Email = 'dup@trg.com',
                Budget_Fit__c = 'High', Customer_Interest__c = 'High',
                Purchase_Timeline__c = 'Immediate', Engagement_Count__c = 5
            );
            insert first;

            Lead checkFirst = [SELECT Lead_Score__c, Lead_Classification__c, Duplicate_Flag__c FROM Lead WHERE Id = :first.Id];
            System.assertEquals(100, checkFirst.Lead_Score__c.intValue());
            System.assertEquals('Hot', checkFirst.Lead_Classification__c);
            System.assertEquals(false, checkFirst.Duplicate_Flag__c);
            System.assertEquals(1, [SELECT COUNT() FROM Lead_Insight__c WHERE Lead__c = :first.Id AND Insight_Type__c = 'Score Snapshot']);

            // Duplicate insert
            Lead second = new Lead(
                LastName = 'Second', Company = 'OtherCo', Email = 'DUP@trg.com',
                Budget_Fit__c = 'Unknown', Customer_Interest__c = 'None', Purchase_Timeline__c = 'Unknown'
            );
            insert second;
            Lead checkSecond = [SELECT Duplicate_Flag__c, Lead_Classification__c FROM Lead WHERE Id = :second.Id];
            System.assertEquals(true, checkSecond.Duplicate_Flag__c);
            System.assertEquals('Unscored', checkSecond.Lead_Classification__c);

            // Unrelated update (Title only) must NOT create a duplicate insight snapshot
            Test.startTest();
            first.Title = 'VP of Sales';
            update first;
            System.assertEquals(1, [SELECT COUNT() FROM Lead_Insight__c WHERE Lead__c = :first.Id AND Insight_Type__c = 'Score Snapshot']);

            // Scoring field update MUST rescore and create a new snapshot
            first.Budget_Fit__c = 'Low';
            first.Customer_Interest__c = 'Low';
            first.Purchase_Timeline__c = '6+ Months';
            first.Engagement_Count__c = 0;
            update first;
            Test.stopTest();

            Lead rescored = [SELECT Lead_Score__c, Lead_Classification__c FROM Lead WHERE Id = :first.Id];
            System.assertEquals(15, rescored.Lead_Score__c.intValue());
            System.assertEquals('Cold', rescored.Lead_Classification__c);
            System.assertEquals(2, [SELECT COUNT() FROM Lead_Insight__c WHERE Lead__c = :first.Id AND Insight_Type__c = 'Score Snapshot']);
        }
    }

    @IsTest
    static void testBulk200InsertAndUpdate() {
        User admin = createAdminWithPermSet();
        System.runAs(admin) {
            List<Lead> leads = new List<Lead>();
            for (Integer i = 0; i < 200; i++) {
                leads.add(new Lead(
                    LastName = 'BulkTrg' + i,
                    Company = 'BulkTrgCo' + i,
                    Email = 'bt' + i + '@salespilot.test',
                    Budget_Fit__c = 'Medium',
                    Customer_Interest__c = 'Medium',
                    Purchase_Timeline__c = '1-3 Months',
                    Engagement_Count__c = 1
                ));
            }

            Test.startTest();
            insert leads;
            for (Lead ld : leads) {
                ld.Budget_Fit__c = 'High';
            }
            update leads;
            Test.stopTest();

            Set<Id> ids = new Map<Id, Lead>(leads).keySet();
            // High (30) + Medium (18) + 1-3M (14) + >=1 (7) = 69 -> Warm
            System.assertEquals(200, [SELECT COUNT() FROM Lead WHERE Id IN :ids AND Lead_Score__c = 69]);
            System.assertEquals(400, [SELECT COUNT() FROM Lead_Insight__c WHERE Lead__c IN :ids AND Insight_Type__c = 'Score Snapshot']);
        }
    }
}
