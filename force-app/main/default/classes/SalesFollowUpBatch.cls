/**
 * @description Bulk-safe Batch Apex scanning open SalesPilot-generated follow-up Tasks
 *              using exact DateTime fields (Follow_Up_Due_At__c and Escalation_At__c).
 *              Excludes Completed, Deferred (cancelled), unrelated, and future Tasks.
 *              Delegates reminder marking and idempotent Lead escalation to FollowUpService.
 */
public with sharing class SalesFollowUpBatch implements Database.Batchable<SObject>, Database.Stateful {

    public Integer totalEvaluated = 0;
    public Integer totalRemindersMarked = 0;
    public Integer totalEscalated = 0;
    public Integer totalSkippedAlready = 0;
    public Integer totalSkippedNotYetDue = 0;
    public Integer totalFailed = 0;

    public Database.QueryLocator start(Database.BatchableContext bc) {
        String prefixPattern = FollowUpService.TASK_SUBJECT_PREFIX + '%';
        Datetime nowDt = FollowUpService.now();
        return Database.getQueryLocator([
            SELECT Id, Subject, Status, IsClosed, ActivityDate, WhoId, OwnerId,
                   Follow_Up_Due_At__c, Escalation_At__c, Last_Reminder_DateTime__c
            FROM Task
            WHERE IsClosed = false
              AND Status NOT IN ('Completed', 'Deferred')
              AND Subject LIKE :prefixPattern
              AND WhoId != null
              AND (Follow_Up_Due_At__c <= :nowDt OR Escalation_At__c <= :nowDt)
            WITH USER_MODE
        ]);
    }

    public void execute(Database.BatchableContext bc, List<SObject> scope) {
        List<Task> tasks = (List<Task>) scope;
        FollowUpService.EscalationSummary summary = FollowUpService.processOverdueTasks(tasks);
        totalEvaluated += summary.tasksEvaluated;
        totalRemindersMarked += summary.remindersMarked;
        totalEscalated += summary.leadsEscalated;
        totalSkippedAlready += summary.skippedAlreadyEscalated;
        totalSkippedNotYetDue += summary.skippedNotYetDue;
        totalFailed += summary.failedUpdates;
    }

    public void finish(Database.BatchableContext bc) {
        System.debug(
            LoggingLevel.INFO,
            'SalesFollowUpBatch finished | Evaluated=' + totalEvaluated +
            ', RemindersMarked=' + totalRemindersMarked +
            ', Escalated=' + totalEscalated +
            ', SkippedAlreadyEscalated=' + totalSkippedAlready +
            ', SkippedNotYetDue=' + totalSkippedNotYetDue +
            ', Failed=' + totalFailed
        );
    }
}
