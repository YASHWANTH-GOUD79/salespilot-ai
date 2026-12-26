/**
 * @description Bulk-safe trigger handler for Opportunity.
 *              Delegates deterministic deal health calculations to OpportunityHealthService.
 *              Recalculates only when health-relevant fields change (zero recursion/extra DML).
 */
public with sharing class OpportunityTriggerHandler {

    public static void handleBeforeInsert(List<Opportunity> newList) {
        if (newList == null || newList.isEmpty()) {
            return;
        }
        OpportunityHealthService.evaluateInMemory(newList);
    }

    public static void handleBeforeUpdate(List<Opportunity> newList, Map<Id, Opportunity> oldMap) {
        if (newList == null || newList.isEmpty() || oldMap == null) {
            return;
        }

        List<Opportunity> toEvaluate = new List<Opportunity>();
        for (Opportunity opp : newList) {
            Opportunity oldOpp = oldMap.get(opp.Id);
            if (oldOpp == null) {
                continue;
            }
            if (hasHealthRelevantChange(opp, oldOpp)) {
                toEvaluate.add(opp);
            }
        }

        if (!toEvaluate.isEmpty()) {
            OpportunityHealthService.evaluateInMemory(toEvaluate);
        }
    }

    private static Boolean hasHealthRelevantChange(Opportunity newOpp, Opportunity oldOpp) {
        return newOpp.StageName != oldOpp.StageName
            || newOpp.Probability != oldOpp.Probability
            || newOpp.CloseDate != oldOpp.CloseDate
            || newOpp.Amount != oldOpp.Amount
            || newOpp.Last_Activity_Date__c != oldOpp.Last_Activity_Date__c
            || newOpp.Loss_Reason__c != oldOpp.Loss_Reason__c
            || newOpp.Originating_Lead_Score__c != oldOpp.Originating_Lead_Score__c;
    }
}
