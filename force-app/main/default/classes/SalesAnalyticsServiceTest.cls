@IsTest
private class SalesAnalyticsServiceTest {

    private static User createUser(String profileName, String permSetName, String aliasPrefix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String key = aliasPrefix + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'Ana', LastName = 'User', Email = key, Username = key,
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
    static void testFullExecutiveDashboardCalculations() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'anaadm');
        Datetime nowDt = Datetime.now();
        FollowUpService.clockOverride = nowDt;

        System.runAs(admin) {
            Lead hot = new Lead(
                LastName = 'Hot', Company = 'HCo',
                Budget_Fit__c = 'High', Customer_Interest__c = 'High',
                Purchase_Timeline__c = 'Immediate', Engagement_Count__c = 5,
                LeadSource = 'Web', Region__c = 'North', Is_Escalated__c = true, OwnerId = admin.Id
            );
            Lead warm = new Lead(
                LastName = 'Warm', Company = 'WCo',
                Budget_Fit__c = 'Medium', Customer_Interest__c = 'Medium',
                Purchase_Timeline__c = '1-3 Months', Engagement_Count__c = 1,
                LeadSource = 'Email', Region__c = 'South', OwnerId = admin.Id
            );
            Lead cold = new Lead(
                LastName = 'Cold', Company = 'CCo',
                Budget_Fit__c = 'Low', Customer_Interest__c = 'Low',
                Purchase_Timeline__c = '6+ Months', Engagement_Count__c = 0,
                LeadSource = 'Web', Region__c = 'East', OwnerId = admin.Id
            );
            insert new List<Lead>{ hot, warm, cold };

            // Open 1: 100000 * 50% = 50000 weighted
            Opportunity openHealthy = new Opportunity(Name = 'Open1', StageName = 'Proposal/Price Quote', Amount = 100000, Probability = 50, CloseDate = Date.today().addDays(3), Deal_Health__c = 'Healthy', OwnerId = admin.Id);
            // Open 2 (overdue): 40000 * 25% = 10000 weighted
            Opportunity openOverdue = new Opportunity(Name = 'Open2', StageName = 'Qualification', Amount = 40000, Probability = 25, CloseDate = Date.today().addDays(-5), Deal_Health__c = 'At Risk', OwnerId = admin.Id);
            // Closed Won: 80000
            Opportunity won = new Opportunity(Name = 'Won1', StageName = 'Closed Won', Amount = 80000, CloseDate = Date.today(), OwnerId = admin.Id);
            // Closed Lost: 20000
            Opportunity lost = new Opportunity(Name = 'Lost1', StageName = 'Closed Lost', Amount = 20000, CloseDate = Date.today(), Loss_Reason__c = 'Price', OwnerId = admin.Id);
            insert new List<Opportunity>{ openHealthy, openOverdue, won, lost };

            // 1 completed SalesPilot task, 1 overdue SalesPilot task, 1 unrelated manual task (must be excluded!)
            insert new List<Task>{
                new Task(WhoId = hot.Id, OwnerId = admin.Id, Subject = FollowUpService.TASK_SUBJECT_PREFIX + 'HCo', Status = 'Completed', Priority = 'High', Follow_Up_Due_At__c = nowDt.addHours(-10)),
                new Task(WhoId = warm.Id, OwnerId = admin.Id, Subject = FollowUpService.TASK_SUBJECT_PREFIX + 'WCo', Status = 'Not Started', Priority = 'Normal', Follow_Up_Due_At__c = nowDt.addHours(-2)),
                new Task(WhoId = cold.Id, OwnerId = admin.Id, Subject = 'Unrelated personal reminder', Status = 'Not Started', Priority = 'Low', Follow_Up_Due_At__c = nowDt.addHours(-2))
            };

            Test.startTest();
            SalesAnalyticsService.ExecutiveDashboard dash = SalesAnalyticsService.getExecutiveDashboard('THIS_MONTH', null, null);
            SalesAnalyticsService.LeadAnalytics allLeads = SalesAnalyticsService.getLeadAnalytics('ALL', null, null);
            SalesAnalyticsService.OpportunityAnalytics allOpps = SalesAnalyticsService.getOpportunityAnalytics('THIS_YEAR', null, null);
            SalesAnalyticsService.FollowUpAnalytics allFu = SalesAnalyticsService.getFollowUpAnalytics('TODAY', null, null);
            List<SalesAnalyticsService.RepPerformance> reps = SalesAnalyticsService.getRepPerformance('THIS_QUARTER', null, null);
            Test.stopTest();
            FollowUpService.clockOverride = null;

            System.assertEquals(3, dash.leads.totalLeads);
            System.assertEquals(1, dash.leads.hotLeads);
            System.assertEquals(1, dash.leads.warmLeads);
            System.assertEquals(1, dash.leads.coldLeads);
            System.assertEquals(1, dash.leads.escalatedLeads);
            System.assertEquals(3, allLeads.totalLeads);

            // Open pipeline excludes Closed Won & Closed Lost
            System.assertEquals(2, dash.opportunities.openOpportunities);
            System.assertEquals(140000, dash.opportunities.pipelineRevenue);
            System.assertEquals(60000, dash.opportunities.weightedPipelineRevenue);
            System.assertEquals(80000, dash.opportunities.closedWonRevenue);
            System.assertEquals(20000, dash.opportunities.closedLostRevenue);
            System.assertEquals(1, dash.opportunities.wonCount);
            System.assertEquals(1, dash.opportunities.lostCount);
            System.assertEquals(50.00, dash.opportunities.winRate);
            System.assertEquals(1, dash.opportunities.overdueOpportunities);
            System.assertEquals(60000, dash.opportunities.averageOpportunityAmount);
            System.assert(allOpps.byStage.size() >= 4);

            // Follow-up analytics excludes unrelated task
            System.assertEquals(1, allFu.openTasks);
            System.assertEquals(1, allFu.completedTasks);
            System.assertEquals(1, allFu.overdueTasks);
            System.assertEquals(50.00, allFu.completionRate);
            System.assertEquals(1, allFu.escalatedLeads);

            System.assert(!reps.isEmpty());
        }
    }

    @IsTest
    static void testDateWindowsEmptyResultsAndErrors() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'anaemp');
        System.runAs(admin) {
            Test.startTest();
            SalesAnalyticsService.ExecutiveDashboard emptyDash = SalesAnalyticsService.getExecutiveDashboard(
                'CUSTOM', Date.today().addDays(-30), Date.today().addDays(-20)
            );
            System.assertEquals(0, emptyDash.leads.totalLeads);
            System.assertEquals(0, emptyDash.opportunities.winRate);
            System.assertEquals(0, emptyDash.followUps.completionRate);

            System.assertNotEquals(null, SalesAnalyticsService.resolveDateWindow('THIS_WEEK', null, null));

            Boolean threw = false;
            try {
                SalesAnalyticsService.resolveDateWindow('CUSTOM', Date.today(), Date.today().addDays(-5));
            } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw, 'Reversed custom date range must throw');

            threw = false;
            try {
                SalesAnalyticsService.resolveDateWindow('CUSTOM', null, null);
            } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw, 'Null custom dates must throw');

            threw = false;
            try {
                SalesAnalyticsService.resolveDateWindow('INVALID_PRESET', null, null);
            } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw, 'Unknown preset must throw');
            Test.stopTest();
        }
    }

    @IsTest
    static void testUnauthorizedUserBlocked() {
        User restricted = createUser('Minimum Access - Salesforce', null, 'ananoac');
        System.runAs(restricted) {
            Boolean blocked = false;
            Test.startTest();
            try {
                SalesAnalyticsService.getExecutiveDashboard('ALL', null, null);
            } catch (AuraHandledException e) {
                blocked = true;
            }
            Test.stopTest();
            System.assertEquals(true, blocked, 'Restricted user must be blocked by USER_MODE');
        }
    }
}
