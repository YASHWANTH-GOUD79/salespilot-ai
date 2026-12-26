/**
 * @description Bulk-safe trigger handler for Lead.
 *              Integrates LeadDuplicateService, LeadScoringService, and LeadAssignmentService
 *              without duplicating business logic or invoking LeadController.
 *              Uses chunk-safe Set<Id>/Set<String> guards instead of static Booleans.
 */
public with sharing class LeadTriggerHandler {

    @TestVisible
    private static Set<Id> processedAfterInsertSnapshotIds = new Set<Id>();

    @TestVisible
    private static Set<String> processedAfterUpdateSnapshotKeys = new Set<String>();

    public static void handleBeforeInsert(List<Lead> newList) {
        if (newList == null || newList.isEmpty()) {
            return;
        }
        LeadDuplicateService.flagDuplicates(newList);
        LeadScoringService.scoreLeadsInMemory(newList);
        LeadAssignmentService.evaluateAssignments(newList);
    }

    public static void handleBeforeUpdate(List<Lead> newList, Map<Id, Lead> oldMap) {
        if (newList == null || newList.isEmpty() || oldMap == null) {
            return;
        }

        List<Lead> dupCandidates = new List<Lead>();
        List<Lead> scoreCandidates = new List<Lead>();

        for (Lead ld : newList) {
            Lead oldLd = oldMap.get(ld.Id);
            if (oldLd == null) {
                continue;
            }
            if (hasDuplicateRelevantChange(ld, oldLd)) {
                dupCandidates.add(ld);
            }
            if (hasScoringRelevantChange(ld, oldLd)) {
                scoreCandidates.add(ld);
            }
        }

        if (!dupCandidates.isEmpty()) {
            LeadDuplicateService.flagDuplicates(dupCandidates);
        }
        if (!scoreCandidates.isEmpty()) {
            LeadScoringService.scoreLeadsInMemory(scoreCandidates);
        }
    }

    public static void handleAfterInsert(List<Lead> newList) {
        if (newList == null || newList.isEmpty()) {
            return;
        }

        List<Lead> toSnapshot = new List<Lead>();
        for (Lead ld : newList) {
            if (ld.Id != null && !processedAfterInsertSnapshotIds.contains(ld.Id)) {
                processedAfterInsertSnapshotIds.add(ld.Id);
                toSnapshot.add(ld);
            }
        }

        if (!toSnapshot.isEmpty()) {
            LeadScoringService.createScoreSnapshots(toSnapshot);
        }
    }

    public static void handleAfterUpdate(List<Lead> newList, Map<Id, Lead> oldMap) {
        if (newList == null || newList.isEmpty() || oldMap == null) {
            return;
        }

        List<Lead> changedScoreLeads = new List<Lead>();
        for (Lead ld : newList) {
            Lead oldLd = oldMap.get(ld.Id);
            if (oldLd == null) {
                continue;
            }
            Boolean scoreChanged = ld.Lead_Score__c != oldLd.Lead_Score__c
                || ld.Lead_Classification__c != oldLd.Lead_Classification__c;
            if (!scoreChanged) {
                continue;
            }
            String dedupKey = String.valueOf(ld.Id) + '|' + String.valueOf(ld.Lead_Score__c) + '|' + String.valueOf(ld.Lead_Classification__c);
            if (!processedAfterUpdateSnapshotKeys.contains(dedupKey)) {
                processedAfterUpdateSnapshotKeys.add(dedupKey);
                changedScoreLeads.add(ld);
            }
        }

        if (!changedScoreLeads.isEmpty()) {
            LeadScoringService.createScoreSnapshots(changedScoreLeads);
        }
    }

    private static Boolean hasDuplicateRelevantChange(Lead newLd, Lead oldLd) {
        return newLd.Email != oldLd.Email
            || newLd.Company != oldLd.Company
            || newLd.Phone != oldLd.Phone;
    }

    private static Boolean hasScoringRelevantChange(Lead newLd, Lead oldLd) {
        return newLd.Budget_Fit__c != oldLd.Budget_Fit__c
            || newLd.Customer_Interest__c != oldLd.Customer_Interest__c
            || newLd.Purchase_Timeline__c != oldLd.Purchase_Timeline__c
            || newLd.Engagement_Count__c != oldLd.Engagement_Count__c;
    }
}
