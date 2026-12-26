/**
 * @description Thin, secure @AuraEnabled controller exposing SalesPilot follow-up Task
 *              queries and actions to Lightning Web Components.
 *
 *              Strictly enforces:
 *              - with sharing + WITH USER_MODE on all queries
 *              - SalesPilot prefix check (FollowUpService.TASK_SUBJECT_PREFIX) so unrelated
 *                Salesforce Tasks are never read, completed, or rescheduled
 *              - Direct delegation to FollowUpService (no duplicated SLA/policy logic)
 *              - Safe AuraHandledException messages (zero stack traces or PII)
 */
public with sharing class FollowUpController {

    private static final Integer MAX_TASK_RESULTS = 200;
    private static final Integer MAX_LEAD_OPTIONS = 100;

    public class FollowUpSummary {
        @AuraEnabled public Integer openCount = 0;
        @AuraEnabled public Integer completedCount = 0;
        @AuraEnabled public Integer overdueCount = 0;
        @AuraEnabled public Integer escalatedCount = 0;
        @AuraEnabled public Integer hotCount = 0;
        @AuraEnabled public Integer warmCount = 0;
        @AuraEnabled public Integer coldCount = 0;
    }

    public class FollowUpItem {
        @AuraEnabled public Id taskId;
        @AuraEnabled public String subject;
        @AuraEnabled public String status;
        @AuraEnabled public String priority;
        @AuraEnabled public Boolean isClosed;
        @AuraEnabled public Boolean isOverdue;
        @AuraEnabled public Date activityDate;
        @AuraEnabled public Datetime followUpDueAt;
        @AuraEnabled public Datetime escalationAt;
        @AuraEnabled public Datetime lastReminderDateTime;
        @AuraEnabled public String ownerName;
        @AuraEnabled public Id ownerId;
        @AuraEnabled public Id leadId;
        @AuraEnabled public String leadName;
        @AuraEnabled public String leadCompany;
        @AuraEnabled public Decimal leadScore;
        @AuraEnabled public String leadClassification;
        @AuraEnabled public String leadStatus;
        @AuraEnabled public Boolean isEscalated;
        @AuraEnabled public String leadOwnerName;
    }

    public class FollowUpListResponse {
        @AuraEnabled public List<FollowUpItem> items = new List<FollowUpItem>();
        @AuraEnabled public FollowUpSummary summary = new FollowUpSummary();
    }

    public class LeadOption {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String company;
        @AuraEnabled public String classification;

        public LeadOption(Lead ld) {
            this.id = ld.Id;
            this.name = ld.Name;
            this.company = ld.Company;
            this.classification = ld.Lead_Classification__c;
        }
    }

    @AuraEnabled(cacheable=true)
    public static FollowUpListResponse getFollowUpTasks(
        String statusFilter,
        String priorityFilter,
        String searchTerm
    ) {
        try {
            String prefixPattern = FollowUpService.TASK_SUBJECT_PREFIX + '%';
            Datetime nowDt = FollowUpService.now();
            Date today = Date.today();

            List<Task> tasks = [
                SELECT Id, Subject, Status, Priority, IsClosed, ActivityDate,
                       OwnerId, Owner.Name, WhoId,
                       Follow_Up_Due_At__c, Escalation_At__c, Last_Reminder_DateTime__c,
                       Description
                FROM Task
                WHERE Subject LIKE :prefixPattern
                WITH USER_MODE
                ORDER BY Follow_Up_Due_At__c ASC NULLS LAST, ActivityDate ASC NULLS LAST
                LIMIT :MAX_TASK_RESULTS
            ];

            Set<Id> leadIds = new Set<Id>();
            for (Task t : tasks) {
                if (t.WhoId != null && t.WhoId.getSObjectType() == Lead.SObjectType) {
                    leadIds.add(t.WhoId);
                }
            }

            Map<Id, Lead> accessibleLeads = fetchAccessibleLeads(leadIds);
            FollowUpListResponse response = new FollowUpListResponse();
            Set<Id> countedEscalatedLeads = new Set<Id>();

            String normStatus = String.isBlank(statusFilter) ? 'ALL' : statusFilter.trim().toUpperCase();
            String normPriority = String.isBlank(priorityFilter) ? 'ALL' : priorityFilter.trim().toUpperCase();
            String normSearch = String.isBlank(searchTerm) ? '' : searchTerm.trim().toLowerCase();

            for (Task t : tasks) {
                FollowUpItem item = buildItem(t, accessibleLeads.get(t.WhoId), nowDt, today);

                // Summary metrics reflect all accessible SalesPilot Tasks consistently
                if (item.isClosed) {
                    response.summary.completedCount += 1;
                } else if (item.status != FollowUpService.STATUS_CANCELLED) {
                    response.summary.openCount += 1;
                    if (item.isOverdue) {
                        response.summary.overdueCount += 1;
                    }
                    if (item.leadClassification == 'Hot') {
                        response.summary.hotCount += 1;
                    } else if (item.leadClassification == 'Warm') {
                        response.summary.warmCount += 1;
                    } else if (item.leadClassification == 'Cold') {
                        response.summary.coldCount += 1;
                    }
                }
                if (item.isEscalated == true && item.leadId != null && !countedEscalatedLeads.contains(item.leadId)) {
                    countedEscalatedLeads.add(item.leadId);
                    response.summary.escalatedCount += 1;
                }

                // Apply requested filters
                if (!matchesStatusFilter(item, normStatus)) {
                    continue;
                }
                if (!matchesPriorityFilter(item, normPriority)) {
                    continue;
                }
                if (String.isNotBlank(normSearch)) {
                    String subj = item.subject == null ? '' : item.subject.toLowerCase();
                    String lName = item.leadName == null ? '' : item.leadName.toLowerCase();
                    String lComp = item.leadCompany == null ? '' : item.leadCompany.toLowerCase();
                    if (!subj.contains(normSearch) && !lName.contains(normSearch) && !lComp.contains(normSearch)) {
                        continue;
                    }
                }

                response.items.add(item);
            }

            return response;
        } catch (Exception e) {
            throw safeException('Unable to load follow-up tasks. Please check your permissions and try again.');
        }
    }

    @AuraEnabled(cacheable=true)
    public static FollowUpItem getFollowUpDetail(Id taskId) {
        if (taskId == null) {
            throw safeException('Task ID is required.');
        }
        try {
            Task t = verifySalesPilotTaskAccess(taskId);
            Set<Id> leadIds = new Set<Id>();
            if (t.WhoId != null && t.WhoId.getSObjectType() == Lead.SObjectType) {
                leadIds.add(t.WhoId);
            }
            Map<Id, Lead> leads = fetchAccessibleLeads(leadIds);
            return buildItem(t, leads.get(t.WhoId), FollowUpService.now(), Date.today());
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to load follow-up task details.');
        }
    }

    @AuraEnabled
    public static FollowUpService.FollowUpResult createFollowUpForLead(Id leadId) {
        if (leadId == null) {
            throw safeException('Lead ID is required.');
        }
        try {
            List<Lead> leads = [
                SELECT Id, Company, Status, IsConverted, OwnerId,
                       Lead_Classification__c, Next_Follow_Up_Date__c
                FROM Lead
                WHERE Id = :leadId
                WITH USER_MODE
                LIMIT 1
            ];
            if (leads.isEmpty()) {
                throw safeException('Lead not found or you do not have access.');
            }
            Lead ld = leads[0];
            if (ld.IsConverted == true || ld.Status == 'Unqualified') {
                throw safeException('Follow-up tasks cannot be created for converted or unqualified Leads.');
            }

            List<FollowUpService.FollowUpResult> results = FollowUpService.createFollowUpTasks(leads);
            return results.isEmpty() ? null : results[0];
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to create follow-up task.');
        }
    }

    @AuraEnabled
    public static Task completeFollowUpTask(Id taskId) {
        if (taskId == null) {
            throw safeException('Task ID is required.');
        }
        try {
            verifySalesPilotTaskAccess(taskId);
            return FollowUpService.completeTask(taskId);
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (DmlException dmle) {
            throw safeException('You do not have permission to complete this follow-up task.');
        } catch (Exception e) {
            throw safeException('Unable to complete follow-up task.');
        }
    }

    @AuraEnabled
    public static Task rescheduleFollowUpTask(Id taskId, Datetime newDueAt) {
        if (taskId == null || newDueAt == null) {
            throw safeException('Task ID and new due date/time are required.');
        }
        try {
            verifySalesPilotTaskAccess(taskId);
            return FollowUpService.rescheduleTask(taskId, newDueAt);
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (DmlException dmle) {
            throw safeException('You do not have permission to reschedule this follow-up task.');
        } catch (Exception e) {
            throw safeException('Unable to reschedule follow-up task.');
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<LeadOption> getLeadOptionsForFollowUp() {
        try {
            List<LeadOption> options = new List<LeadOption>();
            for (Lead ld : [
                SELECT Id, Name, Company, Lead_Classification__c
                FROM Lead
                WHERE IsConverted = false
                  AND Status != 'Unqualified'
                WITH USER_MODE
                ORDER BY Lead_Score__c DESC NULLS LAST, Name ASC
                LIMIT :MAX_LEAD_OPTIONS
            ]) {
                options.add(new LeadOption(ld));
            }
            return options;
        } catch (Exception e) {
            throw safeException('Unable to load Lead options.');
        }
    }

    private static Task verifySalesPilotTaskAccess(Id taskId) {
        List<Task> tasks = [
            SELECT Id, Subject, Status, Priority, IsClosed, ActivityDate,
                   OwnerId, Owner.Name, WhoId,
                   Follow_Up_Due_At__c, Escalation_At__c, Last_Reminder_DateTime__c,
                   Description
            FROM Task
            WHERE Id = :taskId
            WITH USER_MODE
            LIMIT 1
        ];
        if (tasks.isEmpty()) {
            throw safeException('Follow-up task not found or you do not have access.');
        }
        Task t = tasks[0];
        if (String.isBlank(t.Subject) || !t.Subject.startsWith(FollowUpService.TASK_SUBJECT_PREFIX)) {
            throw safeException('Only SalesPilot follow-up tasks can be managed here.');
        }
        return t;
    }

    private static Map<Id, Lead> fetchAccessibleLeads(Set<Id> leadIds) {
        Map<Id, Lead> result = new Map<Id, Lead>();
        if (leadIds == null || leadIds.isEmpty()) {
            return result;
        }
        for (Lead ld : [
            SELECT Id, Name, Company, Lead_Score__c, Lead_Classification__c,
                   Status, Is_Escalated__c, Owner.Name
            FROM Lead
            WHERE Id IN :leadIds
            WITH USER_MODE
        ]) {
            result.put(ld.Id, ld);
        }
        return result;
    }

    private static FollowUpItem buildItem(Task t, Lead ld, Datetime nowDt, Date today) {
        FollowUpItem item = new FollowUpItem();
        item.taskId = t.Id;
        item.subject = t.Subject;
        item.status = t.Status;
        item.priority = t.Priority;
        item.isClosed = (t.IsClosed == true || t.Status == FollowUpService.STATUS_COMPLETED);
        item.activityDate = t.ActivityDate;
        item.followUpDueAt = t.Follow_Up_Due_At__c;
        item.escalationAt = t.Escalation_At__c;
        item.lastReminderDateTime = t.Last_Reminder_DateTime__c;
        item.ownerId = t.OwnerId;
        item.ownerName = t.Owner == null ? null : t.Owner.Name;
        item.isOverdue = !item.isClosed
            && item.status != FollowUpService.STATUS_CANCELLED
            && ((t.Follow_Up_Due_At__c != null && t.Follow_Up_Due_At__c < nowDt)
                || (t.Follow_Up_Due_At__c == null && t.ActivityDate != null && t.ActivityDate < today));

        if (ld != null) {
            item.leadId = ld.Id;
            item.leadName = ld.Name;
            item.leadCompany = ld.Company;
            item.leadScore = ld.Lead_Score__c;
            item.leadClassification = ld.Lead_Classification__c;
            item.leadStatus = ld.Status;
            item.isEscalated = ld.Is_Escalated__c == true;
            item.leadOwnerName = ld.Owner == null ? null : ld.Owner.Name;
        } else {
            item.isEscalated = false;
        }
        return item;
    }

    private static Boolean matchesStatusFilter(FollowUpItem item, String normStatus) {
        if (normStatus == 'ALL') { return true; }
        if (normStatus == 'OPEN') { return !item.isClosed && item.status != FollowUpService.STATUS_CANCELLED; }
        if (normStatus == 'COMPLETED') { return item.isClosed; }
        if (normStatus == 'OVERDUE') { return item.isOverdue; }
        if (normStatus == 'ESCALATED') { return item.isEscalated == true; }
        return true;
    }

    private static Boolean matchesPriorityFilter(FollowUpItem item, String normPriority) {
        if (normPriority == 'ALL') { return true; }
        if (normPriority == 'HOT') { return item.leadClassification == 'Hot' || item.priority == 'High'; }
        if (normPriority == 'WARM') { return item.leadClassification == 'Warm' || item.priority == 'Normal'; }
        if (normPriority == 'COLD') { return item.leadClassification == 'Cold' || item.priority == 'Low'; }
        return true;
    }

    private static AuraHandledException safeException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
