/**
 * @description Thin @AuraEnabled controller for Lead Management, Lead Scoring,
 *              Duplicate Detection, Assignment, and Lead Insights.
 *              Enforces with sharing and USER_MODE database operations.
 *              Never exposes stack traces or sensitive internal details.
 */
public with sharing class LeadController {

    private static final Integer DEFAULT_PAGE_SIZE = 25;
    private static final Integer MAX_PAGE_SIZE = 100;

    public class LeadPageResult {
        @AuraEnabled public List<Lead> records;
        @AuraEnabled public Integer totalCount;
        @AuraEnabled public Integer pageNumber;
        @AuraEnabled public Integer pageSize;

        public LeadPageResult(List<Lead> records, Integer totalCount, Integer pageNumber, Integer pageSize) {
            this.records = records;
            this.totalCount = totalCount;
            this.pageNumber = pageNumber;
            this.pageSize = pageSize;
        }
    }

    public class LeadDetailResult {
        @AuraEnabled public Lead leadRecord;
        @AuraEnabled public List<Lead_Insight__c> insights;
        @AuraEnabled public List<Sales_Interaction__c> interactions;

        public LeadDetailResult(Lead leadRecord, List<Lead_Insight__c> insights, List<Sales_Interaction__c> interactions) {
            this.leadRecord = leadRecord;
            this.insights = insights;
            this.interactions = interactions;
        }
    }

    @AuraEnabled(cacheable=true)
    public static LeadPageResult getLeads(
        String searchTerm,
        String status,
        String classification,
        Boolean duplicatesOnly,
        Integer pageSize,
        Integer pageNumber
    ) {
        try {
            Integer safeSize = (pageSize == null || pageSize <= 0) ? DEFAULT_PAGE_SIZE : Math.min(pageSize, MAX_PAGE_SIZE);
            Integer safePage = (pageNumber == null || pageNumber <= 0) ? 1 : pageNumber;
            Integer offsetVal = (safePage - 1) * safeSize;

            List<String> filters = new List<String>{ 'IsConverted = false' };
            String searchPattern;

            if (String.isNotBlank(searchTerm)) {
                searchPattern = '%' + searchTerm.trim() + '%';
                filters.add('(Name LIKE :searchPattern OR Company LIKE :searchPattern OR Email LIKE :searchPattern)');
            }
            if (String.isNotBlank(status)) {
                filters.add('Status = :status');
            }
            if (String.isNotBlank(classification)) {
                filters.add('Lead_Classification__c = :classification');
            }
            if (duplicatesOnly == true) {
                filters.add('Duplicate_Flag__c = true');
            }

            String whereClause = ' WHERE ' + String.join(filters, ' AND ');
            Integer total = Database.countQuery('SELECT COUNT() FROM Lead' + whereClause + ' WITH USER_MODE');

            String queryStr =
                'SELECT Id, FirstName, LastName, Name, Company, Email, Phone, Status, LeadSource, ' +
                'Industry, Region__c, OwnerId, Owner.Name, Lead_Score__c, Lead_Classification__c, ' +
                'Budget_Fit__c, Customer_Interest__c, Purchase_Timeline__c, Engagement_Count__c, ' +
                'Duplicate_Flag__c, Is_Escalated__c, Next_Follow_Up_Date__c, Last_Scored_Date__c ' +
                'FROM Lead' + whereClause +
                ' WITH USER_MODE ' +
                'ORDER BY Lead_Score__c DESC NULLS LAST, CreatedDate DESC ' +
                'LIMIT :safeSize OFFSET :offsetVal';

            List<Lead> rows = Database.query(queryStr);
            return new LeadPageResult(rows, total, safePage, safeSize);
        } catch (Exception e) {
            throw safeException('Unable to retrieve leads. Please check your permissions and try again.');
        }
    }

    @AuraEnabled(cacheable=true)
    public static LeadDetailResult getLeadDetail(Id leadId) {
        if (leadId == null) {
            throw safeException('Lead ID is required.');
        }
        try {
            List<Lead> leads = [
                SELECT Id, FirstName, LastName, Name, Company, Title, Email, Phone, Status,
                       LeadSource, Industry, Region__c, OwnerId, Owner.Name,
                       Budget_Fit__c, Customer_Interest__c, Purchase_Timeline__c,
                       Engagement_Count__c, Lead_Score__c, Lead_Classification__c,
                       Score_Explanation__c, Priority_Recommendation__c, Last_Scored_Date__c,
                       Duplicate_Flag__c, Is_Escalated__c, Next_Follow_Up_Date__c,
                       Primary_Campaign__c
                FROM Lead
                WHERE Id = :leadId
                WITH USER_MODE
                LIMIT 1
            ];
            if (leads.isEmpty()) {
                throw safeException('Lead record not found or you do not have access.');
            }

            List<Lead_Insight__c> insights = [
                SELECT Id, Name, Insight_Type__c, Source__c, Score_Snapshot__c,
                       Summary__c, Recommended_Action__c, Draft_Content__c,
                       Approval_Status__c, Approved_By__c, Approved_Date__c, CreatedDate
                FROM Lead_Insight__c
                WHERE Lead__c = :leadId
                WITH USER_MODE
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];

            List<Sales_Interaction__c> interactions = [
                SELECT Id, Name, Interaction_Type__c, Interaction_Date__c,
                       Outcome__c, Sentiment__c, Objection_Category__c, Notes__c
                FROM Sales_Interaction__c
                WHERE Lead__c = :leadId
                WITH USER_MODE
                ORDER BY Interaction_Date__c DESC
                LIMIT 50
            ];

            return new LeadDetailResult(leads[0], insights, interactions);
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to load lead details. Please check your permissions and try again.');
        }
    }

    @AuraEnabled
    public static Lead createLead(Lead newLead) {
        if (newLead == null || String.isBlank(newLead.LastName) || String.isBlank(newLead.Company)) {
            throw safeException('Last Name and Company are required to create a Lead.');
        }
        try {
            List<Lead> batch = new List<Lead>{ newLead };
            LeadDuplicateService.flagDuplicates(batch);
            LeadScoringService.scoreLeadsInMemory(batch);
            Database.insert(batch, AccessLevel.USER_MODE);
            return batch[0];
        } catch (DmlException dmle) {
            throw safeException('Unable to create Lead. Verify required fields and permissions.');
        } catch (Exception e) {
            throw safeException('An error occurred while creating the Lead.');
        }
    }

    @AuraEnabled
    public static Lead updateLead(Lead updatedLead) {
        if (updatedLead == null || updatedLead.Id == null) {
            throw safeException('Lead ID is required to update a Lead.');
        }
        try {
            List<Lead> existing = [
                SELECT Id, Email, Company, Phone, Budget_Fit__c, Customer_Interest__c,
                       Purchase_Timeline__c, Engagement_Count__c
                FROM Lead
                WHERE Id = :updatedLead.Id
                WITH USER_MODE
                LIMIT 1
            ];
            if (existing.isEmpty()) {
                throw safeException('Lead record not found or you do not have access.');
            }

            Lead prev = existing[0];
            Lead merged = prev.clone(true, true, false, false);
            if (updatedLead.Email != null) { merged.Email = updatedLead.Email; }
            if (updatedLead.Company != null) { merged.Company = updatedLead.Company; }
            if (updatedLead.Phone != null) { merged.Phone = updatedLead.Phone; }
            if (updatedLead.Budget_Fit__c != null) { merged.Budget_Fit__c = updatedLead.Budget_Fit__c; }
            if (updatedLead.Customer_Interest__c != null) { merged.Customer_Interest__c = updatedLead.Customer_Interest__c; }
            if (updatedLead.Purchase_Timeline__c != null) { merged.Purchase_Timeline__c = updatedLead.Purchase_Timeline__c; }
            if (updatedLead.Engagement_Count__c != null) { merged.Engagement_Count__c = updatedLead.Engagement_Count__c; }

            List<Lead> dupCheck = new List<Lead>{ merged };
            LeadDuplicateService.flagDuplicates(dupCheck);
            LeadScoringService.scoreLeadsInMemory(dupCheck);

            updatedLead.Duplicate_Flag__c = merged.Duplicate_Flag__c;
            updatedLead.Lead_Score__c = merged.Lead_Score__c;
            updatedLead.Lead_Classification__c = merged.Lead_Classification__c;
            updatedLead.Score_Explanation__c = merged.Score_Explanation__c;
            updatedLead.Priority_Recommendation__c = merged.Priority_Recommendation__c;
            updatedLead.Last_Scored_Date__c = merged.Last_Scored_Date__c;

            Database.update(updatedLead, AccessLevel.USER_MODE);
            return updatedLead;
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (DmlException dmle) {
            throw safeException('Unable to update Lead. Verify field values and permissions.');
        } catch (Exception e) {
            throw safeException('An error occurred while updating the Lead.');
        }
    }

    @AuraEnabled
    public static Lead recalculateLeadScore(Id leadId) {
        if (leadId == null) {
            throw safeException('Lead ID is required.');
        }
        try {
            List<Lead> updated = LeadScoringService.recalculateAndSave(new Set<Id>{ leadId });
            if (updated.isEmpty()) {
                throw safeException('Lead record not found or you do not have access.');
            }
            return updated[0];
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to recalculate lead score.');
        }
    }

    @AuraEnabled
    public static List<LeadDuplicateService.DuplicateMatch> checkLeadDuplicates(List<Id> leadIds) {
        if (leadIds == null || leadIds.isEmpty()) {
            throw safeException('At least one Lead ID is required.');
        }
        try {
            return LeadDuplicateService.checkAndSave(new Set<Id>(leadIds));
        } catch (Exception e) {
            throw safeException('Unable to run duplicate detection.');
        }
    }

    @AuraEnabled
    public static List<LeadAssignmentService.AssignmentResult> assignLeads(List<Id> leadIds) {
        if (leadIds == null || leadIds.isEmpty()) {
            throw safeException('At least one Lead ID is required.');
        }
        try {
            return LeadAssignmentService.assignAndSave(new Set<Id>(leadIds));
        } catch (Exception e) {
            throw safeException('Unable to run lead assignment.');
        }
    }

    @AuraEnabled
    public static Lead_Insight__c updateInsightApproval(Id insightId, String approvalStatus) {
        if (insightId == null || (approvalStatus != 'Approved' && approvalStatus != 'Rejected')) {
            throw safeException('Valid Insight ID and approval status (Approved or Rejected) are required.');
        }
        try {
            Lead_Insight__c insight = new Lead_Insight__c(
                Id = insightId,
                Approval_Status__c = approvalStatus,
                Approved_By__c = UserInfo.getUserId(),
                Approved_Date__c = Datetime.now()
            );
            Database.update(insight, AccessLevel.USER_MODE);
            return insight;
        } catch (Exception e) {
            throw safeException('Unable to update insight approval status.');
        }
    }

    private static AuraHandledException safeException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
