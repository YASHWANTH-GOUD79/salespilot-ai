@IsTest
private class OpportunityHealthServiceTest {

    private static User createAdminWithPermSet() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        String key = 'oppadm' + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'Opp', LastName = 'Admin', Email = key, Username = key,
            Alias = 'oppadm', TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US', EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US', ProfileId = p.Id
        );
        insert u;
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'SalesPilot_Admin' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }

    @IsTest
    static void testHealthyAtRiskCriticalAndClosedStates() {
        Date today = Date.today();

        // Healthy open deal: 100 + 5 (lead score >= 75) clamped to 100
        Opportunity healthy = new Opportunity(
            Name = 'Healthy Deal', StageName = 'Proposal/Price Quote',
            CloseDate = today.addDays(20), Amount = 50000, Probability = 70,
            Last_Activity_Date__c = today.addDays(-2), Originating_Lead_Score__c = 85
        );

        // At Risk open deal: Overdue (-35) + missing activity (-10) + low lead (-5) = 50 -> At Risk
        Opportunity atRisk = new Opportunity(
            Name = 'At Risk Deal', StageName = 'Qualification',
            CloseDate = today.addDays(-3), Amount = 25000, Probability = 40,
            Originating_Lead_Score__c = 30
        );

        // Critical open deal: Overdue (-35) + idle 35 days (-25) + missing amount (-10) + low prob (-15) = 15 -> Critical
        Opportunity critical = new Opportunity(
            Name = 'Critical Deal', StageName = 'Prospecting',
            CloseDate = today.addDays(-10), Probability = 10,
            Last_Activity_Date__c = today.addDays(-35)
        );

        // Closed Won: 100 Healthy (closed)
        Opportunity won = new Opportunity(
            Name = 'Won Deal', StageName = 'Closed Won',
            CloseDate = today, Amount = 100000
        );

        // Closed Lost: 0 Critical (closed, not active risk)
        Opportunity lost = new Opportunity(
            Name = 'Lost Deal', StageName = 'Closed Lost',
            CloseDate = today, Amount = 40000, Loss_Reason__c = 'Competitor'
        );

        Test.startTest();
        List<OpportunityHealthService.HealthResult> results = OpportunityHealthService.evaluateInMemory(
            new List<Opportunity>{ healthy, atRisk, critical, won, lost }
        );
        Test.stopTest();

        System.assertEquals(5, results.size());
        System.assertEquals(100, healthy.Deal_Health_Score__c.intValue());
        System.assertEquals('Healthy', healthy.Deal_Health__c);
        System.assertEquals(50, atRisk.Deal_Health_Score__c.intValue());
        System.assertEquals('At Risk', atRisk.Deal_Health__c);
        System.assertEquals(15, critical.Deal_Health_Score__c.intValue());
        System.assertEquals('Critical', critical.Deal_Health__c);
        System.assertEquals(100, won.Deal_Health_Score__c.intValue());
        System.assertEquals('Healthy', won.Deal_Health__c);
        System.assertEquals(true, results[3].isClosed);
        System.assertEquals(0, lost.Deal_Health_Score__c.intValue());
        System.assertEquals('Critical', lost.Deal_Health__c);
        System.assertEquals(true, results[4].isClosed);
        System.assert(lost.Risk_Summary__c.contains('Competitor'));
    }

    @IsTest
    static void testClosingSoonIdle14DaysAndNullGuards() {
        Date today = Date.today();
        // Closing within 7 days & low prob (-15) + idle 16 days (-15) = 70 -> Healthy boundary
        Opportunity boundary = new Opportunity(
            Name = 'Boundary', StageName = 'Negotiation/Review',
            CloseDate = today.addDays(4), Amount = 15000, Probability = 40,
            Last_Activity_Date__c = today.addDays(-16)
        );
        Opportunity missingClose = new Opportunity(
            Name = 'NoCloseDate', StageName = 'Prospecting', Amount = 5000, Probability = 30
        );

        Test.startTest();
        OpportunityHealthService.evaluateInMemory(new List<Opportunity>{ boundary, missingClose });
        System.assertEquals(0, OpportunityHealthService.evaluateInMemory(null).size());
        System.assertEquals(0, OpportunityHealthService.recalculateAndSave(new Set<Id>()).size());
        System.assertEquals('At Risk', OpportunityHealthService.classifyHealth(null));
        Test.stopTest();

        System.assertEquals(70, boundary.Deal_Health_Score__c.intValue());
        System.assertEquals('Healthy', boundary.Deal_Health__c);
        System.assertEquals(75, missingClose.Deal_Health_Score__c.intValue(), 'Missing close (-15) + no activity (-10) = 75');
    }

    @IsTest
    static void testBulk200OpportunitiesRecalculateAndSave() {
        User admin = createAdminWithPermSet();
        System.runAs(admin) {
            List<Opportunity> bulkOpps = new List<Opportunity>();
            for (Integer i = 0; i < 200; i++) {
                bulkOpps.add(new Opportunity(
                    Name = 'BulkOpp ' + i,
                    StageName = 'Prospecting',
                    CloseDate = Date.today().addDays(30),
                    Amount = 10000,
                    Probability = 50,
                    Last_Activity_Date__c = Date.today()
                ));
            }
            insert bulkOpps;
            Set<Id> ids = new Map<Id, Opportunity>(bulkOpps).keySet();

            Test.startTest();
            List<OpportunityHealthService.HealthResult> results = OpportunityHealthService.recalculateAndSave(ids);
            Test.stopTest();

            System.assertEquals(200, results.size());
            Integer healthyCount = [SELECT COUNT() FROM Opportunity WHERE Id IN :ids AND Deal_Health__c = 'Healthy'];
            System.assertEquals(200, healthyCount);
        }
    }
}
