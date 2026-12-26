@IsTest
private class FollowUpControllerTest {

    private static User createUser(String profileName, String permSetName, String aliasPrefix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String key = aliasPrefix + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'FUC', LastName = 'User', Email = key, Username = key,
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
    static void testListFilterSummaryDetailAndLifecycle() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'fucadm');
        Datetime baseDt = Datetime.now().addHours(-10);
        FollowUpService.clockOverride = baseDt;

        System.runAs(admin) {
            Lead hotLead = new Lead(
                LastName = 'HotProspect', Company = 'HotCorp',
                Budget_Fit__c = 'High', Customer_Interest__c = 'High',
                Purchase_Timeline__c = 'Immediate', Engagement_Count__c = 5,
                Is_Escalated__c = true, OwnerId = admin.Id
            );
            Lead warmLead = new Lead(
                LastName = 'WarmProspect', Company = 'WarmCorp',
                Budget_Fit__c = 'Medium', Customer_Interest__c = 'Medium',
                Purchase_Timeline__c = '1-3 Months', Engagement_Count__c = 1,
                OwnerId = admin.Id
            );
            insert new List<Lead>{ hotLead, warmLead };

            // Create SalesPilot follow-up via controller for Hot Lead
            FollowUpService.FollowUpResult created = FollowUpController.createFollowUpForLead(hotLead.Id);
            System.assertEquals(true, created.created);
            System.assertEquals('Hot_Policy', created.policyUsed);

            // Create an overdue completed Task & an unrelated manual Task (must be excluded!)
            Task completedTask = new Task(
                WhoId = warmLead.Id, OwnerId = admin.Id,
                Subject = FollowUpService.TASK_SUBJECT_PREFIX + 'WarmCorp',
                Status = 'Completed', Priority = 'Normal',
                Follow_Up_Due_At__c = baseDt.addHours(-20)
            );
            Task unrelatedTask = new Task(
                WhoId = warmLead.Id, OwnerId = admin.Id,
                Subject = 'Personal coffee reminder',
                Status = 'Not Started', Priority = 'Low'
            );
            insert new List<Task>{ completedTask, unrelatedTask };

            Test.startTest();
            FollowUpService.clockOverride = Datetime.now();
            FollowUpController.FollowUpListResponse allResp = FollowUpController.getFollowUpTasks('ALL', 'ALL', null);
            System.assertEquals(2, allResp.items.size(), 'Unrelated Task must be excluded');
            System.assertEquals(1, allResp.summary.openCount);
            System.assertEquals(1, allResp.summary.completedCount);
            System.assertEquals(1, allResp.summary.overdueCount);
            System.assertEquals(1, allResp.summary.escalatedCount);
            System.assertEquals(1, allResp.summary.hotCount);

            // Filters
            System.assertEquals(1, FollowUpController.getFollowUpTasks('OPEN', 'HOT', 'HotCorp').items.size());
            System.assertEquals(1, FollowUpController.getFollowUpTasks('COMPLETED', 'WARM', null).items.size());
            System.assertEquals(1, FollowUpController.getFollowUpTasks('OVERDUE', 'ALL', null).items.size());
            System.assertEquals(1, FollowUpController.getFollowUpTasks('ESCALATED', 'ALL', null).items.size());
            System.assertEquals(0, FollowUpController.getFollowUpTasks('ALL', 'COLD', null).items.size());

            // Detail
            FollowUpController.FollowUpItem detail = FollowUpController.getFollowUpDetail(created.taskId);
            System.assertEquals(hotLead.Id, detail.leadId);
            System.assertEquals('Hot', detail.leadClassification);
            System.assertEquals(100, detail.leadScore.intValue());

            // Lead options
            List<FollowUpController.LeadOption> options = FollowUpController.getLeadOptionsForFollowUp();
            System.assertEquals(2, options.size());

            // Reschedule recalculates Escalation_At__c (+24h for Hot) and resets Last_Reminder_DateTime__c
            Datetime newDue = Datetime.now().addHours(12);
            FollowUpController.rescheduleFollowUpTask(created.taskId, newDue);
            Task rescheduled = [SELECT Follow_Up_Due_At__c, Escalation_At__c, Last_Reminder_DateTime__c FROM Task WHERE Id = :created.taskId];
            System.assertEquals(newDue, rescheduled.Follow_Up_Due_At__c);
            System.assertEquals(newDue.addHours(24), rescheduled.Escalation_At__c);
            System.assertEquals(null, rescheduled.Last_Reminder_DateTime__c);

            // Complete task
            FollowUpController.completeFollowUpTask(created.taskId);
            System.assertEquals('Completed', [SELECT Status FROM Task WHERE Id = :created.taskId].Status);

            // Unrelated task must be rejected on detail/complete/reschedule
            assertRejected('detail unrelated', 'DETAIL', unrelatedTask.Id);
            assertRejected('complete unrelated', 'COMPLETE', unrelatedTask.Id);
            assertRejected('reschedule unrelated', 'RESCHEDULE', unrelatedTask.Id);
            Test.stopTest();
            FollowUpService.clockOverride = null;
        }
    }

    @IsTest
    static void testNullInvalidInputsAndEmptyResults() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'fucneg');
        System.runAs(admin) {
            Test.startTest();
            FollowUpController.FollowUpListResponse emptyResp = FollowUpController.getFollowUpTasks('ALL', 'ALL', null);
            System.assertEquals(0, emptyResp.items.size());
            System.assertEquals(0, emptyResp.summary.openCount);

            assertRejected('detail null', 'DETAIL', null);
            assertRejected('create null', 'CREATE', null);
            assertRejected('complete null', 'COMPLETE', null);
            assertRejected('reschedule null', 'RESCHEDULE', null);
            Test.stopTest();
        }
    }

    @IsTest
    static void testUnauthorizedUserBlocked() {
        User restricted = createUser('Minimum Access - Salesforce', null, 'fucnoac');
        System.runAs(restricted) {
            Boolean blocked = false;
            Test.startTest();
            try {
                FollowUpController.getLeadOptionsForFollowUp();
            } catch (AuraHandledException e) {
                blocked = true;
            }
            Test.stopTest();
            System.assertEquals(true, blocked, 'Restricted user must be blocked by USER_MODE');
        }
    }

    private static void assertRejected(String label, String action, Id targetId) {
        Boolean threw = false;
        try {
            if (action == 'DETAIL') { FollowUpController.getFollowUpDetail(targetId); }
            else if (action == 'CREATE') { FollowUpController.createFollowUpForLead(targetId); }
            else if (action == 'COMPLETE') { FollowUpController.completeFollowUpTask(targetId); }
            else if (action == 'RESCHEDULE') { FollowUpController.rescheduleFollowUpTask(targetId, null); }
        } catch (AuraHandledException e) {
            threw = true;
            System.assert(!e.getMessage().contains('StackTrace'), 'Must never expose stack trace');
        }
        System.assertEquals(true, threw, label + ' must throw AuraHandledException');
    }
}
