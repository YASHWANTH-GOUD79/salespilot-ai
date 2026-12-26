@IsTest
private class OpportunityTriggerHandlerTest {

    private static User createAdminWithPermSet() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        String key = 'otrgadm' + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'OTrg', LastName = 'Admin', Email = key, Username = key,
            Alias = 'otrgadm', TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US', EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US', ProfileId = p.Id
        );
        insert u;
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'SalesPilot_Admin' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }

    @IsTest
    static void testInsertUpdateClosedWonLostAndUnrelated() {
        User admin = createAdminWithPermSet();
        System.runAs(admin) {
            Opportunity opp = new Opportunity(
                Name = 'TrgDeal', StageName = 'Proposal/Price Quote',
                CloseDate = Date.today().addDays(20), Amount = 50000,
                Probability = 60, Last_Activity_Date__c = Date.today()
            );
            insert opp;

            Opportunity inserted = [SELECT Deal_Health__c, Deal_Health_Score__c FROM Opportunity WHERE Id = :opp.Id];
            System.assertEquals('Healthy', inserted.Deal_Health__c);
            System.assertEquals(100, inserted.Deal_Health_Score__c.intValue());

            Test.startTest();
            // Unrelated update (Name) does not degrade health
            opp.Name = 'TrgDeal Renamed';
            update opp;
            System.assertEquals(100, [SELECT Deal_Health_Score__c FROM Opportunity WHERE Id = :opp.Id].Deal_Health_Score__c.intValue());

            // Overdue close date triggers health recalculation
            opp.CloseDate = Date.today().addDays(-10);
            opp.Probability = 10;
            update opp;
            System.assertEquals('At Risk', [SELECT Deal_Health__c FROM Opportunity WHERE Id = :opp.Id].Deal_Health__c);

            // Closed Won -> Healthy (100)
            opp.StageName = 'Closed Won';
            update opp;
            Opportunity won = [SELECT Deal_Health__c, Deal_Health_Score__c FROM Opportunity WHERE Id = :opp.Id];
            System.assertEquals('Healthy', won.Deal_Health__c);
            System.assertEquals(100, won.Deal_Health_Score__c.intValue());

            // Closed Lost with reason -> Critical (0)
            opp.StageName = 'Closed Lost';
            opp.Loss_Reason__c = 'Competitor';
            update opp;
            Opportunity lost = [SELECT Deal_Health__c, Deal_Health_Score__c FROM Opportunity WHERE Id = :opp.Id];
            System.assertEquals('Critical', lost.Deal_Health__c);
            System.assertEquals(0, lost.Deal_Health_Score__c.intValue());
            Test.stopTest();
        }
    }

    @IsTest
    static void testBulk200InsertAndUpdate() {
        User admin = createAdminWithPermSet();
        System.runAs(admin) {
            List<Opportunity> opps = new List<Opportunity>();
            for (Integer i = 0; i < 200; i++) {
                opps.add(new Opportunity(
                    Name = 'BulkOppTrg ' + i,
                    StageName = 'Prospecting',
                    CloseDate = Date.today().addDays(30),
                    Amount = 15000,
                    Probability = 50,
                    Last_Activity_Date__c = Date.today()
                ));
            }

            Test.startTest();
            insert opps;
            for (Opportunity o : opps) {
                o.CloseDate = Date.today().addDays(-5);
            }
            update opps;
            Test.stopTest();

            Set<Id> ids = new Map<Id, Opportunity>(opps).keySet();
            System.assertEquals(200, [SELECT COUNT() FROM Opportunity WHERE Id IN :ids AND Deal_Health__c = 'At Risk']);
        }
    }
}
