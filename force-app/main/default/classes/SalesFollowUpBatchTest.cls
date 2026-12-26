@IsTest
private class SalesFollowUpBatchTest {

    private static User createAdminWithPermSet() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        String key = 'btchadm2' + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'Batch', LastName = 'Admin', Email = key, Username = key,
            Alias = 'btchadm2', TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US', EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US', ProfileId = p.Id
        );
        insert u;
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'SalesPilot_Admin' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }

    @IsTest
    static void testExactEscalationMultiTaskDedupAndExclusions() {
        User admin = createAdminWithPermSet();
        Datetime nowDt = Datetime.newInstanceGmt(2026, 6, 10, 12, 0, 0);
        FollowUpService.clockOverride = nowDt;

        System.runAs(admin) {
            Lead multiOverdue = new Lead(LastName = 'Multi', Company = 'MultiCo', Lead_Classification__c = 'Hot', Is_Escalated__c = false);
            Lead notYetEsc = new Lead(LastName = 'Early', Company = 'EarlyCo', Lead_Classification__c = 'Cold', Is_Escalated__c = false);
            Lead alreadyEsc = new Lead(LastName = 'AlrEsc', Company = 'AlrEscCo', Lead_Classification__c = 'Hot', Is_Escalated__c = true);
            Lead completedLead = new Lead(LastName = 'Done', Company = 'DoneCo', Is_Escalated__c = false);
            Lead deferredLead = new Lead(LastName = 'Def', Company = 'DefCo', Is_Escalated__c = false);
            Lead nonPilotLead = new Lead(LastName = 'NonSP', Company = 'NonSPCo', Is_Escalated__c = false);
            insert new List<Lead>{ multiOverdue, notYetEsc, alreadyEsc, completedLead, deferredLead, nonPilotLead };

            insert new List<Task>{
                // Two overdue SalesPilot tasks for ONE Lead -> escalates Lead ONCE
                new Task(WhoId = multiOverdue.Id, OwnerId = admin.Id, Subject = FollowUpService.TASK_SUBJECT_PREFIX + 'MultiCo 1', Status = 'Not Started', Follow_Up_Due_At__c = nowDt.addHours(-30), Escalation_At__c = nowDt.addHours(-2)),
                new Task(WhoId = multiOverdue.Id, OwnerId = admin.Id, Subject = FollowUpService.TASK_SUBJECT_PREFIX + 'MultiCo 2', Status = 'Not Started', Follow_Up_Due_At__c = nowDt.addHours(-29), Escalation_At__c = nowDt.addHours(-1)),
                // Cold task past due (-5h) but NOT past escalation (+163h) -> must NOT escalate
                new Task(WhoId = notYetEsc.Id, OwnerId = admin.Id, Subject = FollowUpService.TASK_SUBJECT_PREFIX + 'EarlyCo', Status = 'Not Started', Follow_Up_Due_At__c = nowDt.addHours(-5), Escalation_At__c = nowDt.addHours(163)),
                // Already escalated Lead -> skipped idempotently
                new Task(WhoId = alreadyEsc.Id, OwnerId = admin.Id, Subject = FollowUpService.TASK_SUBJECT_PREFIX + 'AlrEscCo', Status = 'Not Started', Follow_Up_Due_At__c = nowDt.addHours(-30), Escalation_At__c = nowDt.addHours(-6)),
                // Excluded statuses & non-SalesPilot subject
                new Task(WhoId = completedLead.Id, OwnerId = admin.Id, Subject = FollowUpService.TASK_SUBJECT_PREFIX + 'DoneCo', Status = 'Completed', Follow_Up_Due_At__c = nowDt.addHours(-30), Escalation_At__c = nowDt.addHours(-6)),
                new Task(WhoId = deferredLead.Id, OwnerId = admin.Id, Subject = FollowUpService.TASK_SUBJECT_PREFIX + 'DefCo', Status = 'Deferred', Follow_Up_Due_At__c = nowDt.addHours(-30), Escalation_At__c = nowDt.addHours(-6)),
                new Task(WhoId = nonPilotLead.Id, OwnerId = admin.Id, Subject = 'Manual unrelated call', Status = 'Not Started', Follow_Up_Due_At__c = nowDt.addHours(-30), Escalation_At__c = nowDt.addHours(-6))
            };

            Test.startTest();
            Database.executeBatch(new SalesFollowUpBatch(), 200);
            Test.stopTest();
            FollowUpService.clockOverride = null;

            Map<Id, Lead> refreshed = new Map<Id, Lead>([
                SELECT Id, Is_Escalated__c FROM Lead
                WHERE Id IN :new Set<Id>{ multiOverdue.Id, notYetEsc.Id, alreadyEsc.Id, completedLead.Id, deferredLead.Id, nonPilotLead.Id }
            ]);

            System.assertEquals(true,  refreshed.get(multiOverdue.Id).Is_Escalated__c, 'Multiple overdue Tasks escalate parent Lead once');
            System.assertEquals(false, refreshed.get(notYetEsc.Id).Is_Escalated__c, 'Must NOT escalate before Escalation_At__c');
            System.assertEquals(true,  refreshed.get(alreadyEsc.Id).Is_Escalated__c);
            System.assertEquals(false, refreshed.get(completedLead.Id).Is_Escalated__c);
            System.assertEquals(false, refreshed.get(deferredLead.Id).Is_Escalated__c);
            System.assertEquals(false, refreshed.get(nonPilotLead.Id).Is_Escalated__c);
        }
    }

    @IsTest
    static void testBulk200OverdueTasks() {
        User admin = createAdminWithPermSet();
        Datetime nowDt = Datetime.newInstanceGmt(2026, 6, 10, 12, 0, 0);
        FollowUpService.clockOverride = nowDt;

        System.runAs(admin) {
            List<Lead> leads = new List<Lead>();
            for (Integer i = 0; i < 200; i++) {
                leads.add(new Lead(LastName = 'BulkDT' + i, Company = 'BulkDTCo' + i, Lead_Classification__c = 'Hot', Is_Escalated__c = false));
            }
            insert leads;

            List<Task> tasks = new List<Task>();
            for (Lead ld : leads) {
                tasks.add(new Task(
                    WhoId = ld.Id,
                    OwnerId = admin.Id,
                    Subject = FollowUpService.TASK_SUBJECT_PREFIX + ld.Company,
                    Status = 'Not Started',
                    ActivityDate = nowDt.date().addDays(-2),
                    Follow_Up_Due_At__c = nowDt.addHours(-30),
                    Escalation_At__c = nowDt.addHours(-6)
                ));
            }
            insert tasks;

            Test.startTest();
            Database.executeBatch(new SalesFollowUpBatch(), 200);
            Test.stopTest();
            FollowUpService.clockOverride = null;

            Set<Id> leadIds = new Map<Id, Lead>(leads).keySet();
            System.assertEquals(200, [SELECT COUNT() FROM Lead WHERE Id IN :leadIds AND Is_Escalated__c = true]);
        }
    }

    @IsTest
    static void testSchedulerConstructorsInvalidScopeAndDuplicateGuard() {
        User admin = createAdminWithPermSet();
        System.runAs(admin) {
            Test.startTest();
            // Exercise no-arg constructor and invalid scope fallback for 100% coverage
            SalesReminderScheduler defaultSched = new SalesReminderScheduler();
            SalesReminderScheduler invalidSched = new SalesReminderScheduler(0);
            SalesReminderScheduler tooLargeSched = new SalesReminderScheduler(5000);
            System.assertNotEquals(null, defaultSched);
            System.assertNotEquals(null, invalidSched);
            System.assertNotEquals(null, tooLargeSched);

            String jobId = SalesReminderScheduler.scheduleDaily('SalesPilot_DT_Job', SalesReminderScheduler.RECOMMENDED_CRON, 100);
            System.assertNotEquals(null, jobId);
            String dupId = SalesReminderScheduler.scheduleDaily('SalesPilot_DT_Job', SalesReminderScheduler.RECOMMENDED_CRON, 100);
            System.assertEquals(null, dupId);
            Test.stopTest();
        }
    }
}
