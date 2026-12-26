/**
 * @description Bulk-safe DateTime-accurate Follow-Up Task Management, Reminder Tracking,
 *              and Escalation Service.
 *
 *              Policy timing definition (from Follow_Up_Policy__mdt):
 *              - Follow_Up_Due_At__c = Created/Scheduled time + Initial_Due_Hours__c
 *              - Escalation_At__c    = Follow_Up_Due_At__c    + Escalation_Hours__c
 *              - Reminder eligible   = Open Task at/after Follow_Up_Due_At__c AND
 *                                      (Last_Reminder_DateTime__c == null ? Follow_Up_Due_At__c : Last_Reminder_DateTime__c)
 *                                      + Reminder_Interval_Hours__c <= now()
 *
 *              Notifications are intentionally NOT sent from Apex. Future Flows react to:
 *              - Lead.Is_Escalated__c changing false -> true (Overdue_Follow_Up_Escalation)
 *              - Task.Last_Reminder_DateTime__c updating (reminder Flow dependency)
 */
public with sharing class FollowUpService {

    public static final String TASK_SUBJECT_PREFIX = '[SalesPilot Follow-Up] ';
    public static final String STATUS_NOT_STARTED = 'Not Started';
    public static final String STATUS_COMPLETED = 'Completed';
    public static final String STATUS_CANCELLED = 'Deferred';

    @TestVisible
    private static List<Follow_Up_Policy__mdt> testPoliciesOverride;

    @TestVisible
    private static Datetime clockOverride;

    public static Datetime now() {
        return clockOverride != null ? clockOverride : Datetime.now();
    }

    public class FollowUpResult {
        @AuraEnabled public Id recordId;
        @AuraEnabled public Id taskId;
        @AuraEnabled public Boolean created;
        @AuraEnabled public String policyUsed;
        @AuraEnabled public Datetime followUpDueAt;
        @AuraEnabled public Datetime escalationAt;
        @AuraEnabled public String message;

        public FollowUpResult(Id recordId, Id taskId, Boolean created, String policyUsed, String message) {
            this.recordId = recordId;
            this.taskId = taskId;
            this.created = created;
            this.policyUsed = policyUsed;
            this.message = message;
        }
    }

    public class EscalationSummary {
        public Integer tasksEvaluated = 0;
        public Integer remindersMarked = 0;
        public Integer leadsEscalated = 0;
        public Integer skippedAlreadyEscalated = 0;
        public Integer skippedNotYetDue = 0;
        public Integer skippedMissingParent = 0;
        public Integer failedUpdates = 0;
    }

    /**
     * @description Creates SalesPilot follow-up Tasks for eligible Leads using exact DateTime
     *              deadlines computed from Follow_Up_Policy__mdt.
     */
    public static List<FollowUpResult> createFollowUpTasks(List<Lead> leads) {
        List<FollowUpResult> results = new List<FollowUpResult>();
        if (leads == null || leads.isEmpty()) {
            return results;
        }

        Map<String, Follow_Up_Policy__mdt> policyByClass = loadActivePolicies();
        if (policyByClass.isEmpty()) {
            for (Lead ld : leads) {
                if (ld != null) {
                    results.add(new FollowUpResult(ld.Id, null, false, null, 'No active Follow_Up_Policy__mdt records found.'));
                }
            }
            return results;
        }

        Set<Id> leadIds = new Set<Id>();
        for (Lead ld : leads) {
            if (ld != null && ld.Id != null) {
                leadIds.add(ld.Id);
            }
        }

        String prefixPattern = TASK_SUBJECT_PREFIX + '%';
        Set<Id> leadsWithOpenTask = new Set<Id>();
        if (!leadIds.isEmpty()) {
            for (Task existing : [
                SELECT Id, WhoId
                FROM Task
                WHERE WhoId IN :leadIds
                  AND IsClosed = false
                  AND Status NOT IN ('Completed', 'Deferred')
                  AND Subject LIKE :prefixPattern
                WITH USER_MODE
            ]) {
                leadsWithOpenTask.add(existing.WhoId);
            }
        }

        List<Task> tasksToInsert = new List<Task>();
        List<Integer> resultIndexes = new List<Integer>();
        List<Lead> leadsToUpdateDueDate = new List<Lead>();
        Datetime nowDt = now();

        for (Lead ld : leads) {
            if (ld == null || ld.Id == null) {
                continue;
            }
            if (ld.IsConverted == true || ld.Status == 'Unqualified') {
                results.add(new FollowUpResult(ld.Id, null, false, null, 'Lead is converted or unqualified.'));
                continue;
            }
            if (leadsWithOpenTask.contains(ld.Id)) {
                results.add(new FollowUpResult(ld.Id, null, false, null, 'Skipped: open SalesPilot follow-up Task already exists.'));
                continue;
            }
            if (ld.OwnerId == null) {
                results.add(new FollowUpResult(ld.Id, null, false, null, 'Skipped: Lead has no owner assigned.'));
                continue;
            }

            Follow_Up_Policy__mdt policy = resolvePolicy(ld.Lead_Classification__c, policyByClass);
            if (policy == null) {
                results.add(new FollowUpResult(ld.Id, null, false, null, 'No matching Follow_Up_Policy__mdt for classification: ' + ld.Lead_Classification__c));
                continue;
            }

            Integer dueHours = policy.Initial_Due_Hours__c == null ? 24 : Math.max(1, policy.Initial_Due_Hours__c.intValue());
            Integer escHours = policy.Escalation_Hours__c == null ? 72 : Math.max(1, policy.Escalation_Hours__c.intValue());
            Datetime dueAt = nowDt.addHours(dueHours);
            Datetime escalationAt = dueAt.addHours(escHours);
            String labelName = String.isBlank(ld.Company) ? String.valueOf(ld.Id) : ld.Company;

            Task t = new Task(
                WhoId = ld.Id,
                OwnerId = ld.OwnerId,
                Subject = TASK_SUBJECT_PREFIX + labelName,
                Priority = String.isBlank(policy.Default_Task_Priority__c) ? 'Normal' : policy.Default_Task_Priority__c,
                Status = STATUS_NOT_STARTED,
                ActivityDate = dueAt.date(),
                Follow_Up_Due_At__c = dueAt,
                Escalation_At__c = escalationAt,
                Last_Reminder_DateTime__c = null,
                Description = 'Automated SalesPilot follow-up (Policy: ' + policy.DeveloperName + ').'
            );
            tasksToInsert.add(t);
            resultIndexes.add(results.size());

            FollowUpResult fr = new FollowUpResult(ld.Id, null, false, policy.DeveloperName, 'Pending insert');
            fr.followUpDueAt = dueAt;
            fr.escalationAt = escalationAt;
            results.add(fr);

            if (ld.Next_Follow_Up_Date__c == null) {
                leadsToUpdateDueDate.add(new Lead(Id = ld.Id, Next_Follow_Up_Date__c = dueAt.date()));
            }
        }

        if (!tasksToInsert.isEmpty()) {
            Database.SaveResult[] saveResults = Database.insert(tasksToInsert, false, AccessLevel.USER_MODE);
            for (Integer i = 0; i < saveResults.size(); i++) {
                FollowUpResult fr = results[resultIndexes[i]];
                if (saveResults[i].isSuccess()) {
                    fr.taskId = saveResults[i].getId();
                    fr.created = true;
                    fr.message = 'Follow-up Task created.';
                } else {
                    fr.message = 'Failed to create follow-up Task.';
                }
            }
        }

        if (!leadsToUpdateDueDate.isEmpty()) {
            Database.update(leadsToUpdateDueDate, false, AccessLevel.USER_MODE);
        }

        return results;
    }

    public static Task completeTask(Id taskId) {
        if (taskId == null) {
            throw safeException('Task ID is required.');
        }
        Task t = new Task(Id = taskId, Status = STATUS_COMPLETED);
        Database.update(t, AccessLevel.USER_MODE);
        return t;
    }

    /**
     * @description Date-based reschedule convenience overload (preserves backwards compatibility).
     */
    public static Task rescheduleTask(Id taskId, Date newDueDate) {
        if (taskId == null || newDueDate == null) {
            throw safeException('Task ID and new due date are required.');
        }
        Datetime newDueAt = Datetime.newInstance(newDueDate, Time.newInstance(9, 0, 0, 0));
        return rescheduleTask(taskId, newDueAt);
    }

    /**
     * @description DateTime-accurate reschedule: updates Follow_Up_Due_At__c, ActivityDate,
     *              recalculates Escalation_At__c from the parent Lead's active policy,
     *              and resets Last_Reminder_DateTime__c.
     */
    public static Task rescheduleTask(Id taskId, Datetime newDueAt) {
        if (taskId == null || newDueAt == null) {
            throw safeException('Task ID and new due date/time are required.');
        }

        List<Task> tasks = [
            SELECT Id, WhoId, Subject
            FROM Task
            WHERE Id = :taskId
            WITH USER_MODE
            LIMIT 1
        ];
        if (tasks.isEmpty()) {
            throw safeException('Task not found or you do not have access.');
        }

        Integer escHours = 72;
        if (tasks[0].WhoId != null && tasks[0].WhoId.getSObjectType() == Lead.SObjectType) {
            List<Lead> parentLeads = [
                SELECT Id, Lead_Classification__c
                FROM Lead
                WHERE Id = :tasks[0].WhoId
                WITH USER_MODE
                LIMIT 1
            ];
            if (!parentLeads.isEmpty()) {
                Follow_Up_Policy__mdt policy = resolvePolicy(parentLeads[0].Lead_Classification__c, loadActivePolicies());
                if (policy != null && policy.Escalation_Hours__c != null) {
                    escHours = Math.max(1, policy.Escalation_Hours__c.intValue());
                }
            }
        }

        Task t = new Task(
            Id = taskId,
            ActivityDate = newDueAt.date(),
            Follow_Up_Due_At__c = newDueAt,
            Escalation_At__c = newDueAt.addHours(escHours),
            Last_Reminder_DateTime__c = null
        );
        Database.update(t, AccessLevel.USER_MODE);
        return t;
    }

    /**
     * @description Pure deterministic reminder eligibility check (no DML, no notifications).
     */
    public static Boolean isReminderEligible(Task t, Follow_Up_Policy__mdt policy, Datetime asOf) {
        if (t == null || policy == null || asOf == null) {
            return false;
        }
        if (t.IsClosed == true || t.Status == STATUS_COMPLETED || t.Status == STATUS_CANCELLED) {
            return false;
        }
        if (String.isBlank(t.Subject) || !t.Subject.startsWith(TASK_SUBJECT_PREFIX)) {
            return false;
        }
        if (t.Follow_Up_Due_At__c == null || asOf < t.Follow_Up_Due_At__c) {
            return false;
        }
        Integer intervalHours = policy.Reminder_Interval_Hours__c == null ? 12 : Math.max(1, policy.Reminder_Interval_Hours__c.intValue());
        Datetime anchor = (t.Last_Reminder_DateTime__c != null) ? t.Last_Reminder_DateTime__c : t.Follow_Up_Due_At__c;
        return asOf >= anchor.addHours(intervalHours);
    }

    /**
     * @description Evaluates SalesPilot Tasks for BOTH:
     *              1. Reminder eligibility -> updates Task.Last_Reminder_DateTime__c (for future Flow)
     *              2. Escalation deadline  -> checks Escalation_At__c <= now() and flips
     *                                         Lead.Is_Escalated__c = true ONCE (idempotent).
     *              Zero emails/notifications are sent directly from Apex.
     */
    public static EscalationSummary processOverdueTasks(List<Task> tasks) {
        EscalationSummary summary = new EscalationSummary();
        if (tasks == null || tasks.isEmpty()) {
            return summary;
        }

        summary.tasksEvaluated = tasks.size();
        Datetime nowDt = now();
        Map<String, Follow_Up_Policy__mdt> policyByClass = loadActivePolicies();

        List<Task> eligibleTasks = new List<Task>();
        Set<Id> parentLeadIds = new Set<Id>();

        for (Task t : tasks) {
            if (t == null || t.WhoId == null) {
                summary.skippedMissingParent += 1;
                continue;
            }
            if (t.IsClosed == true || t.Status == STATUS_COMPLETED || t.Status == STATUS_CANCELLED) {
                continue;
            }
            if (String.isBlank(t.Subject) || !t.Subject.startsWith(TASK_SUBJECT_PREFIX)) {
                continue;
            }
            if (t.WhoId.getSObjectType() == Lead.SObjectType) {
                eligibleTasks.add(t);
                parentLeadIds.add(t.WhoId);
            }
        }

        if (parentLeadIds.isEmpty()) {
            return summary;
        }

        Map<Id, Lead> leadMap = new Map<Id, Lead>([
            SELECT Id, OwnerId, IsConverted, Is_Escalated__c, Lead_Classification__c
            FROM Lead
            WHERE Id IN :parentLeadIds
              AND IsConverted = false
            WITH USER_MODE
        ]);

        List<Task> tasksToMarkReminder = new List<Task>();
        Set<Id> leadsToEscalateIds = new Set<Id>();

        for (Task t : eligibleTasks) {
            Lead parent = leadMap.get(t.WhoId);
            if (parent == null || parent.OwnerId == null) {
                summary.skippedMissingParent += 1;
                continue;
            }

            Follow_Up_Policy__mdt policy = resolvePolicy(parent.Lead_Classification__c, policyByClass);

            // 1. Reminder eligibility check (stamps Last_Reminder_DateTime__c for Flow reaction)
            if (isReminderEligible(t, policy, nowDt)) {
                tasksToMarkReminder.add(new Task(Id = t.Id, Last_Reminder_DateTime__c = nowDt));
            }

            // 2. Exact DateTime escalation check (never relies solely on ActivityDate)
            if (t.Escalation_At__c != null && nowDt >= t.Escalation_At__c) {
                if (parent.Is_Escalated__c == true) {
                    summary.skippedAlreadyEscalated += 1;
                } else {
                    leadsToEscalateIds.add(parent.Id);
                }
            } else {
                summary.skippedNotYetDue += 1;
            }
        }

        if (!tasksToMarkReminder.isEmpty()) {
            Database.SaveResult[] remResults = Database.update(tasksToMarkReminder, false, AccessLevel.USER_MODE);
            for (Database.SaveResult sr : remResults) {
                if (sr.isSuccess()) {
                    summary.remindersMarked += 1;
                } else {
                    summary.failedUpdates += 1;
                }
            }
        }

        if (!leadsToEscalateIds.isEmpty()) {
            List<Lead> toUpdate = new List<Lead>();
            for (Id ldId : leadsToEscalateIds) {
                toUpdate.add(new Lead(Id = ldId, Is_Escalated__c = true));
            }
            Database.SaveResult[] escResults = Database.update(toUpdate, false, AccessLevel.USER_MODE);
            for (Database.SaveResult sr : escResults) {
                if (sr.isSuccess()) {
                    summary.leadsEscalated += 1;
                } else {
                    summary.failedUpdates += 1;
                }
            }
        }

        return summary;
    }

    @TestVisible
    private static Map<String, Follow_Up_Policy__mdt> loadActivePolicies() {
        List<Follow_Up_Policy__mdt> source = (testPoliciesOverride != null)
            ? testPoliciesOverride
            : Follow_Up_Policy__mdt.getAll().values();

        Map<String, Follow_Up_Policy__mdt> byClass = new Map<String, Follow_Up_Policy__mdt>();
        for (Follow_Up_Policy__mdt p : source) {
            if (p != null && p.Is_Active__c == true && String.isNotBlank(p.Lead_Classification__c)) {
                byClass.put(p.Lead_Classification__c.trim().toLowerCase(), p);
            }
        }
        return byClass;
    }

    private static Follow_Up_Policy__mdt resolvePolicy(String classification, Map<String, Follow_Up_Policy__mdt> policyByClass) {
        if (String.isNotBlank(classification)) {
            Follow_Up_Policy__mdt exact = policyByClass.get(classification.trim().toLowerCase());
            if (exact != null) {
                return exact;
            }
        }
        return policyByClass.get('warm');
    }

    private static AuraHandledException safeException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
