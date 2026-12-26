/**
 * @description Thin @AuraEnabled controller for Opportunity Management, Pipeline Board,
 *              and Deal Health calculations. Enforces with sharing and USER_MODE operations.
 *              Respects existing validation rules (e.g., Require_Loss_Reason_On_Closed_Lost).
 */
public with sharing class OpportunityController {

    private static final Integer DEFAULT_LIMIT = 50;
    private static final Integer MAX_LIMIT = 200;

    public class PipelineStageGroup {
        @AuraEnabled public String stageName;
        @AuraEnabled public Integer dealCount;
        @AuraEnabled public Decimal totalAmount;
        @AuraEnabled public List<Opportunity> opportunities;

        public PipelineStageGroup(String stageName) {
            this.stageName = stageName;
            this.dealCount = 0;
            this.totalAmount = 0;
            this.opportunities = new List<Opportunity>();
        }
    }

    public class OpportunityDetailResult {
        @AuraEnabled public Opportunity opportunityRecord;
        @AuraEnabled public List<Lead_Insight__c> insights;
        @AuraEnabled public List<Sales_Interaction__c> interactions;

        public OpportunityDetailResult(
            Opportunity opportunityRecord,
            List<Lead_Insight__c> insights,
            List<Sales_Interaction__c> interactions
        ) {
            this.opportunityRecord = opportunityRecord;
            this.insights = insights;
            this.interactions = interactions;
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<Opportunity> getOpportunities(String stageName, String dealHealth, Boolean openOnly, Integer maxRecords) {
        try {
            Integer safeLimit = (maxRecords == null || maxRecords <= 0) ? DEFAULT_LIMIT : Math.min(maxRecords, MAX_LIMIT);
            List<String> filters = new List<String>();

            if (openOnly == true) {
                filters.add('IsClosed = false');
            }
            if (String.isNotBlank(stageName)) {
                filters.add('StageName = :stageName');
            }
            if (String.isNotBlank(dealHealth)) {
                filters.add('Deal_Health__c = :dealHealth');
            }

            String whereClause = filters.isEmpty() ? '' : ' WHERE ' + String.join(filters, ' AND ');
            String queryStr =
                'SELECT Id, Name, AccountId, Account.Name, OwnerId, Owner.Name, StageName, ' +
                'Amount, Probability, CloseDate, IsClosed, IsWon, Deal_Health__c, ' +
                'Deal_Health_Score__c, Risk_Summary__c, Last_Activity_Date__c, ' +
                'Loss_Reason__c, Originating_Lead_Score__c, CampaignId ' +
                'FROM Opportunity' + whereClause +
                ' WITH USER_MODE ' +
                'ORDER BY CloseDate ASC NULLS LAST, Amount DESC NULLS LAST ' +
                'LIMIT :safeLimit';

            return Database.query(queryStr);
        } catch (Exception e) {
            throw safeException('Unable to retrieve opportunities. Please check your permissions and try again.');
        }
    }

    @AuraEnabled(cacheable=true)
    public static OpportunityDetailResult getOpportunityDetail(Id opportunityId) {
        if (opportunityId == null) {
            throw safeException('Opportunity ID is required.');
        }
        try {
            List<Opportunity> opps = [
                SELECT Id, Name, AccountId, Account.Name, OwnerId, Owner.Name, StageName,
                       Amount, Probability, CloseDate, IsClosed, IsWon, Deal_Health__c,
                       Deal_Health_Score__c, Risk_Summary__c, Last_Activity_Date__c,
                       Loss_Reason__c, Originating_Lead_Score__c, CampaignId, Description
                FROM Opportunity
                WHERE Id = :opportunityId
                WITH USER_MODE
                LIMIT 1
            ];
            if (opps.isEmpty()) {
                throw safeException('Opportunity record not found or you do not have access.');
            }

            List<Lead_Insight__c> insights = [
                SELECT Id, Name, Insight_Type__c, Source__c, Score_Snapshot__c,
                       Summary__c, Recommended_Action__c, Approval_Status__c,
                       Approved_By__c, Approved_Date__c, CreatedDate
                FROM Lead_Insight__c
                WHERE Opportunity__c = :opportunityId
                WITH USER_MODE
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];

            List<Sales_Interaction__c> interactions = [
                SELECT Id, Name, Interaction_Type__c, Interaction_Date__c,
                       Outcome__c, Sentiment__c, Objection_Category__c, Notes__c
                FROM Sales_Interaction__c
                WHERE Opportunity__c = :opportunityId
                WITH USER_MODE
                ORDER BY Interaction_Date__c DESC
                LIMIT 50
            ];

            return new OpportunityDetailResult(opps[0], insights, interactions);
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to load opportunity details.');
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<PipelineStageGroup> getPipelineBoard() {
        try {
            List<Opportunity> opps = [
                SELECT Id, Name, Account.Name, StageName, Amount, Probability, CloseDate,
                       Deal_Health__c, Deal_Health_Score__c, Owner.Name, IsClosed, IsWon
                FROM Opportunity
                WHERE IsClosed = false
                WITH USER_MODE
                ORDER BY CloseDate ASC NULLS LAST
                LIMIT 500
            ];

            Map<String, PipelineStageGroup> byStage = new Map<String, PipelineStageGroup>();
            for (Opportunity opp : opps) {
                String st = String.isBlank(opp.StageName) ? 'Unspecified' : opp.StageName;
                if (!byStage.containsKey(st)) {
                    byStage.put(st, new PipelineStageGroup(st));
                }
                PipelineStageGroup grp = byStage.get(st);
                grp.opportunities.add(opp);
                grp.dealCount += 1;
                grp.totalAmount += (opp.Amount == null ? 0 : opp.Amount);
            }
            return byStage.values();
        } catch (Exception e) {
            throw safeException('Unable to load opportunity pipeline board.');
        }
    }

    @AuraEnabled
    public static Opportunity createOpportunity(Opportunity newOpp) {
        if (newOpp == null || String.isBlank(newOpp.Name) || String.isBlank(newOpp.StageName) || newOpp.CloseDate == null) {
            throw safeException('Name, StageName, and CloseDate are required to create an Opportunity.');
        }
        if (newOpp.StageName.equalsIgnoreCase(OpportunityHealthService.STAGE_CLOSED_LOST) && String.isBlank(newOpp.Loss_Reason__c)) {
            throw safeException('Loss Reason is required when creating a Closed Lost Opportunity.');
        }
        try {
            OpportunityHealthService.evaluateInMemory(new List<Opportunity>{ newOpp });
            Database.insert(newOpp, AccessLevel.USER_MODE);
            return newOpp;
        } catch (DmlException dmle) {
            throw safeException('Unable to create Opportunity. Check required fields, validation rules, and permissions.');
        } catch (Exception e) {
            throw safeException('An error occurred while creating the Opportunity.');
        }
    }

    @AuraEnabled
    public static Opportunity updateOpportunity(Opportunity updatedOpp) {
        if (updatedOpp == null || updatedOpp.Id == null) {
            throw safeException('Opportunity ID is required to update an Opportunity.');
        }
        try {
            List<Opportunity> existing = [
                SELECT Id, StageName, Probability, CloseDate, Amount,
                       Last_Activity_Date__c, Loss_Reason__c, Originating_Lead_Score__c,
                       IsClosed, IsWon
                FROM Opportunity
                WHERE Id = :updatedOpp.Id
                WITH USER_MODE
                LIMIT 1
            ];
            if (existing.isEmpty()) {
                throw safeException('Opportunity record not found or you do not have access.');
            }

            Opportunity merged = existing[0].clone(true, true, false, false);
            if (updatedOpp.StageName != null) { merged.StageName = updatedOpp.StageName; }
            if (updatedOpp.Probability != null) { merged.Probability = updatedOpp.Probability; }
            if (updatedOpp.CloseDate != null) { merged.CloseDate = updatedOpp.CloseDate; }
            if (updatedOpp.Amount != null) { merged.Amount = updatedOpp.Amount; }
            if (updatedOpp.Last_Activity_Date__c != null) { merged.Last_Activity_Date__c = updatedOpp.Last_Activity_Date__c; }
            if (updatedOpp.Loss_Reason__c != null) { merged.Loss_Reason__c = updatedOpp.Loss_Reason__c; }
            if (updatedOpp.Originating_Lead_Score__c != null) { merged.Originating_Lead_Score__c = updatedOpp.Originating_Lead_Score__c; }

            if (merged.StageName != null && merged.StageName.equalsIgnoreCase(OpportunityHealthService.STAGE_CLOSED_LOST) && String.isBlank(merged.Loss_Reason__c)) {
                throw safeException('Please select a Loss Reason when closing an Opportunity as Lost.');
            }

            OpportunityHealthService.evaluateInMemory(new List<Opportunity>{ merged });
            updatedOpp.Deal_Health__c = merged.Deal_Health__c;
            updatedOpp.Deal_Health_Score__c = merged.Deal_Health_Score__c;
            updatedOpp.Risk_Summary__c = merged.Risk_Summary__c;

            Database.update(updatedOpp, AccessLevel.USER_MODE);
            return updatedOpp;
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (DmlException dmle) {
            throw safeException('Unable to update Opportunity. Check validation rules and field permissions.');
        } catch (Exception e) {
            throw safeException('An error occurred while updating the Opportunity.');
        }
    }

    @AuraEnabled
    public static OpportunityHealthService.HealthResult recalculateDealHealth(Id opportunityId) {
        if (opportunityId == null) {
            throw safeException('Opportunity ID is required.');
        }
        try {
            List<OpportunityHealthService.HealthResult> results =
                OpportunityHealthService.recalculateAndSave(new Set<Id>{ opportunityId });
            if (results.isEmpty()) {
                throw safeException('Opportunity record not found or you do not have access.');
            }
            return results[0];
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to recalculate Opportunity deal health.');
        }
    }

    private static AuraHandledException safeException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
