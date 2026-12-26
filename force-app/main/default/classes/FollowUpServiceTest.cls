@IsTest
private class FollowUpServiceTest {

    private static User createUser(String profileName, String permSetName, String aliasPrefix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String key = aliasPrefix + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'FU', LastName = 'User', Email = key, Username = key,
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
    static void testExactHourlyDeadlinesAndDuplicatePrevention() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'fuadm2');
        Datetime baseTime = Datetime.newInstanceGmt(2026, 6, 1, 10, 0, 0);
        FollowUpService.clockOverride = baseTime;

        System.runAs(admin) {
            Lead hot = new Lead(
                LastName = 'Hot', Company = 'HotCo',
                Budget_Fit__c = 'High', Customer_Interest__c = 'High',
                Purchase_Timeline__c = 'Immediate', Engagement_Count__c = 5,
                Status = 'Open - Not Contacted', OwnerId = admin.Id
            );
            Lead warm = new Lead(
                LastName = 'Warm', Company = 'WarmCo',
                Budget_Fit__c = 'Medium', Customer_Interest__c = 'Medium',
                Purchase_Timeline__c = '1-3 Months', Engagement_Count__c = 1,
                Status = 'Open - Not Contacted', OwnerId = admin.Id
            );
            Lead cold = new Lead(
                LastName = 'Cold', Company = 'ColdCo',
                Budget_Fit__c = 'Low', Customer_Interest__c = 'Low',
                Purchase_Timeline__c = '6+ Months', Engagement_Count__c = 0,
                Status = 'Open - Not Contacted', OwnerId = admin.Id
            );
            Lead unqual = new Lead(
                LastName = 'Unq', Company = 'UnqCo',
                Budget_Fit__c = 'High', Customer_Interest__c = 'High',
                Purchase_Timeline__c = 'Immediate', Engagement_Count__c = 5,
                Status = 'Unqualified', OwnerId = admin.Id
            );
            insert new List<Lead>{ hot, warm, cold, unqual };
            Map<Id, Lead> reloaded = new Map<Id, Lead>([
                SELECT Id, Company, Status, IsConverted, OwnerId, Lead_Classification__c, Next_Follow_Up_Date__c
                FROM Lead
                WHERE Id IN :new Set<Id>{ hot.Id, warm.Id, cold.Id, unqual.Id }
            ]);
            hot = reloaded.get(hot.Id);
            warm = reloaded.get(warm.Id);
            cold = reloaded.get(cold.Id);
            unqual = reloaded.get(unqual.Id);

            Test.startTest();
            List<FollowUpService.FollowUpResult> firstRun = FollowUpService.createFollowUpTasks(
                new List<Lead>{ hot, warm, cold, unqual }
            );
            List<FollowUpService.FollowUpResult> secondRun = FollowUpService.createFollowUpTasks(
                new List<Lead>{ hot, warm, cold }
            );
            Test.stopTest();
            FollowUpService.clockOverride = null;

            Map<Id, FollowUpService.FollowUpResult> byLead = new Map<Id, FollowUpService.FollowUpResult>();
            for (FollowUpService.FollowUpResult r : firstRun) {
                byLead.put(r.recordId, r);
            }

            // Hot: 4h due, +24h escalation = +28h from base
            System.assertEquals(baseTime.addHours(4),  byLead.get(hot.Id).followUpDueAt);
            System.assertEquals(baseTime.addHours(28), byLead.get(hot.Id).escalationAt);
            // Warm: 24h due, +72h escalation = +96h from base
            System.assertEquals(baseTime.addHours(24), byLead.get(warm.Id).followUpDueAt);
            System.assertEquals(baseTime.addHours(96), byLead.get(warm.Id).escalationAt);
            // Cold: 72h due, +168h escalation = +240h from base
            System.assertEquals(baseTime.addHours(72),  byLead.get(cold.Id).followUpDueAt);
            System.assertEquals(baseTime.addHours(240), byLead.get(cold.Id).escalationAt);
            System.assertEquals(false, byLead.get(unqual.Id).created);

            for (FollowUpService.FollowUpResult r2 : secondRun) {
                System.assertEquals(false, r2.created, 'Duplicate Task must be prevented');
            }
        }
    }

    @IsTest
    static void testReminderEligibilityMultipleIntervalsAndReschedule() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'furem');
        Datetime baseTime = Datetime.newInstanceGmt(2026, 6, 1, 10, 0, 0);
        FollowUpService.clockOverride = baseTime;

        System.runAs(admin) {
            Lead hot = new Lead(
                LastName = 'RemHot', Company = 'RemHotCo',
                Budget_Fit__c = 'High', Customer_Interest__c = 'High',
                Purchase_Timeline__c = 'Immediate', Engagement_Count__c = 5,
                OwnerId = admin.Id
            );
            insert hot;
            hot = [SELECT Id, Company, Status, IsConverted, OwnerId, Lead_Classification__c, Next_Follow_Up_Date__c FROM Lead WHERE Id = :hot.Id];
            List<FollowUpService.FollowUpResult> created = FollowUpService.createFollowUpTasks(new List<Lead>{ hot });
            Id taskId = created[0].taskId;

            Task t = [
                SELECT Id, WhoId, Subject, Status, IsClosed, Follow_Up_Due_At__c, Escalation_At__c, Last_Reminder_DateTime__c
                FROM Task WHERE Id = :taskId
            ];

            Test.startTest();
            // Hot policy: due +4h, reminder interval 4h, escalation +24h after due (+28h total)
            FollowUpService.clockOverride = baseTime.addHours(7); // only 3h past due
            FollowUpService.EscalationSummary earlySum = FollowUpService.processOverdueTasks(new List<Task>{ t });
            System.assertEquals(0, earlySum.remindersMarked, 'Reminder must NOT trigger before 4h interval');
            System.assertEquals(0, earlySum.leadsEscalated, 'Must NOT escalate early');

            // At +8h (4h past due) -> first reminder marks, still NO escalation
            FollowUpService.clockOverride = baseTime.addHours(8);
            FollowUpService.EscalationSummary rem1 = FollowUpService.processOverdueTasks(new List<Task>{ t });
            System.assertEquals(1, rem1.remindersMarked, 'First reminder must trigger at due + 4h');
            System.assertEquals(0, rem1.leadsEscalated, 'Must NOT escalate before +28h');

            // Reload task: at +11h (only 3h after first reminder) -> no second reminder
            t = [SELECT Id, WhoId, Subject, Status, IsClosed, Follow_Up_Due_At__c, Escalation_At__c, Last_Reminder_DateTime__c FROM Task WHERE Id = :taskId];
            FollowUpService.clockOverride = baseTime.addHours(11);
            System.assertEquals(0, FollowUpService.processOverdueTasks(new List<Task>{ t }).remindersMarked);

            // At +12h (4h after first reminder) -> second reminder marks
            FollowUpService.clockOverride = baseTime.addHours(12);
            System.assertEquals(1, FollowUpService.processOverdueTasks(new List<Task>{ t }).remindersMarked);

            // Reschedule resets reminder and recomputes Escalation_At__c = newDue + 24h
            Datetime newDue = baseTime.addHours(48);
            FollowUpService.rescheduleTask(taskId, newDue);
            Task resched = [SELECT Follow_Up_Due_At__c, Escalation_At__c, Last_Reminder_DateTime__c FROM Task WHERE Id = :taskId];
            System.assertEquals(newDue, resched.Follow_Up_Due_At__c);
            System.assertEquals(newDue.addHours(24), resched.Escalation_At__c);
            System.assertEquals(null, resched.Last_Reminder_DateTime__c);

            // Complete task
            FollowUpService.completeTask(taskId);
            System.assertEquals('Completed', [SELECT Status FROM Task WHERE Id = :taskId].Status);

            // Empty metadata check
            FollowUpService.testPoliciesOverride = new List<Follow_Up_Policy__mdt>();
            List<FollowUpService.FollowUpResult> emptyMeta = FollowUpService.createFollowUpTasks(new List<Lead>{ hot });
            FollowUpService.testPoliciesOverride = null;
            System.assertEquals(false, emptyMeta[0].created);
            Test.stopTest();
            FollowUpService.clockOverride = null;
        }
    }

    @IsTest
    static void testNegativeInputsAndNullGuards() {
        Boolean threw = false;
        try { FollowUpService.completeTask(null); } catch (AuraHandledException e) { threw = true; }
        System.assertEquals(true, threw);

        threw = false;
        try { FollowUpService.rescheduleTask(null, (Date) null); } catch (AuraHandledException e) { threw = true; }
        System.assertEquals(true, threw);

        threw = false;
        try { FollowUpService.rescheduleTask(null, (Datetime) null); } catch (AuraHandledException e) { threw = true; }
        System.assertEquals(true, threw);

        System.assertEquals(0, FollowUpService.createFollowUpTasks(null).size());
        System.assertEquals(0, FollowUpService.processOverdueTasks(null).tasksEvaluated);
        System.assertEquals(false, FollowUpService.isReminderEligible(null, null, null));
    }
}
