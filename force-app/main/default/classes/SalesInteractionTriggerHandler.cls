/**
 * @description Bulk-safe trigger handler for Sales_Interaction__c.
 *              Synchronizes system-maintained Lookup roll-ups:
 *              - Lead.Engagement_Count__c (aggregate COUNT; triggers Lead re-scoring via LeadTrigger)
 *              - Opportunity.Last_Activity_Date__c (aggregate MAX Interaction_Date__c; triggers deal health update)
 *
 *              Uses a narrowly scoped private without sharing nested helper (RollupExecutor)
 *              strictly for these two aggregate roll-ups and atomic SYSTEM_MODE parent updates,
 *              matching native Salesforce Roll-Up Summary semantics under Private OWD and
 *              read-only FLS on derived fields. No system-mode APIs are exposed to controllers or LWCs.
 */
public with sharing class SalesInteractionTriggerHandler {

    /**
     * @description Handles after insert, after delete, and after undelete.
     */
    public static void handleAfterChange(
        List<Sales_Interaction__c> newList,
        List<Sales_Interaction__c> oldList
    ) {
        Set<Id> leadIds = new Set<Id>();
        Set<Id> oppIds = new Set<Id>();

        collectParentIds(newList, leadIds, oppIds);
        collectParentIds(oldList, leadIds, oppIds);

        executeRollups(leadIds, oppIds);
    }

    /**
     * @description Handles after update, recalculating affected parents ONLY when
     *              Lead__c, Opportunity__c, or Interaction_Date__c changed.
     *              Skips aggregate queries and parent DML for unrelated edits (e.g., Notes__c).
     */
    public static void handleAfterUpdate(
        List<Sales_Interaction__c> newList,
        Map<Id, Sales_Interaction__c> oldMap
    ) {
        if (newList == null || newList.isEmpty() || oldMap == null) {
            return;
        }

        Set<Id> leadIds = new Set<Id>();
        Set<Id> oppIds = new Set<Id>();

        for (Sales_Interaction__c rec : newList) {
            Sales_Interaction__c oldRec = oldMap.get(rec.Id);
            if (oldRec == null) {
                continue;
            }
            if (rec.Lead__c != oldRec.Lead__c) {
                if (oldRec.Lead__c != null) {
                    leadIds.add(oldRec.Lead__c);
                }
                if (rec.Lead__c != null) {
                    leadIds.add(rec.Lead__c);
                }
            }
            if (rec.Opportunity__c != oldRec.Opportunity__c || rec.Interaction_Date__c != oldRec.Interaction_Date__c) {
                if (oldRec.Opportunity__c != null) {
                    oppIds.add(oldRec.Opportunity__c);
                }
                if (rec.Opportunity__c != null) {
                    oppIds.add(rec.Opportunity__c);
                }
            }
        }

        executeRollups(leadIds, oppIds);
    }

    private static void executeRollups(Set<Id> leadIds, Set<Id> oppIds) {
        if (leadIds.isEmpty() && oppIds.isEmpty()) {
            return;
        }
        RollupExecutor executor = new RollupExecutor();
        if (!leadIds.isEmpty()) {
            executor.syncLeadEngagementCounts(leadIds);
        }
        if (!oppIds.isEmpty()) {
            executor.syncOpportunityLastActivityDates(oppIds);
        }
    }

    private static void collectParentIds(List<Sales_Interaction__c> records, Set<Id> leadIds, Set<Id> oppIds) {
        if (records == null) {
            return;
        }
        for (Sales_Interaction__c rec : records) {
            if (rec == null) {
                continue;
            }
            if (rec.Lead__c != null) {
                leadIds.add(rec.Lead__c);
            }
            if (rec.Opportunity__c != null) {
                oppIds.add(rec.Opportunity__c);
            }
        }
    }

    /**
     * @description Strictly private system-context executor restricted exclusively to:
     *              1. COUNT(Id) of Sales_Interaction__c grouped by Lead__c -> Lead.Engagement_Count__c
     *              2. MAX(Interaction_Date__c) grouped by Opportunity__c -> Opportunity.Last_Activity_Date__c
     *              Uses atomic DML (allOrNone = true) so failures cannot commit stale aggregates.
     */
    private without sharing class RollupExecutor {

        public void syncLeadEngagementCounts(Set<Id> leadIds) {
            Map<Id, Integer> countsByLead = new Map<Id, Integer>();
            for (Id ldId : leadIds) {
                countsByLead.put(ldId, 0);
            }

            for (AggregateResult ar : [
                SELECT Lead__c ldId, COUNT(Id) cnt
                FROM Sales_Interaction__c
                WHERE Lead__c IN :leadIds
                WITH SYSTEM_MODE
                GROUP BY Lead__c
            ]) {
                countsByLead.put((Id) ar.get('ldId'), (Integer) ar.get('cnt'));
            }

            List<Lead> leadsToUpdate = new List<Lead>();
            for (Id ldId : countsByLead.keySet()) {
                leadsToUpdate.add(new Lead(Id = ldId, Engagement_Count__c = countsByLead.get(ldId)));
            }

            if (!leadsToUpdate.isEmpty()) {
                Database.SaveResult[] results = Database.update(leadsToUpdate, true, AccessLevel.SYSTEM_MODE);
                verifySaveResults(results, 'Lead engagement roll-up failed.');
            }
        }

        public void syncOpportunityLastActivityDates(Set<Id> oppIds) {
            Map<Id, Date> latestDateByOpp = new Map<Id, Date>();
            for (Id oId : oppIds) {
                latestDateByOpp.put(oId, null);
            }

            for (AggregateResult ar : [
                SELECT Opportunity__c oppId, MAX(Interaction_Date__c) maxDt
                FROM Sales_Interaction__c
                WHERE Opportunity__c IN :oppIds
                WITH SYSTEM_MODE
                GROUP BY Opportunity__c
            ]) {
                Datetime maxDt = (Datetime) ar.get('maxDt');
                if (maxDt != null) {
                    latestDateByOpp.put((Id) ar.get('oppId'), maxDt.date());
                }
            }

            List<Opportunity> oppsToUpdate = new List<Opportunity>();
            for (Id oId : latestDateByOpp.keySet()) {
                oppsToUpdate.add(new Opportunity(Id = oId, Last_Activity_Date__c = latestDateByOpp.get(oId)));
            }

            if (!oppsToUpdate.isEmpty()) {
                Database.SaveResult[] results = Database.update(oppsToUpdate, true, AccessLevel.SYSTEM_MODE);
                verifySaveResults(results, 'Opportunity activity date roll-up failed.');
            }
        }

        private void verifySaveResults(Database.SaveResult[] results, String safeMessage) {
            for (Database.SaveResult sr : results) {
                if (!sr.isSuccess()) {
                    throw new DmlException(safeMessage);
                }
            }
        }
    }
}
