/**
 * @description Bulk-safe configurable Lead Assignment Service reading Lead_Assignment_Rule__mdt.
 *              Evaluates active rules in Priority__c ASC (tie-break DeveloperName ASC),
 *              verifies Queue or active User target existence before reassigning,
 *              and preserves the existing OwnerId whenever no valid target is found.
 */
public with sharing class LeadAssignmentService {

    @TestVisible
    private static List<Lead_Assignment_Rule__mdt> testRulesOverride;

    public class AssignmentResult {
        @AuraEnabled public Id leadId;
        @AuraEnabled public Boolean assigned;
        @AuraEnabled public Id previousOwnerId;
        @AuraEnabled public Id newOwnerId;
        @AuraEnabled public String ruleName;
        @AuraEnabled public String reason;

        public AssignmentResult(Id leadId, Boolean assigned, Id prevOwner, Id newOwner, String ruleName, String reason) {
            this.leadId = leadId;
            this.assigned = assigned;
            this.previousOwnerId = prevOwner;
            this.newOwnerId = newOwner;
            this.ruleName = ruleName;
            this.reason = reason;
        }
    }

    private class RuleComparator implements Comparable {
        public Lead_Assignment_Rule__mdt rule;
        public RuleComparator(Lead_Assignment_Rule__mdt rule) {
            this.rule = rule;
        }
        public Integer compareTo(Object otherObj) {
            RuleComparator other = (RuleComparator) otherObj;
            Decimal a = this.rule.Priority__c == null ? 999999 : this.rule.Priority__c;
            Decimal b = other.rule.Priority__c == null ? 999999 : other.rule.Priority__c;
            if (a < b) {
                return -1;
            }
            if (a > b) {
                return 1;
            }
            String na = this.rule.DeveloperName == null ? '' : this.rule.DeveloperName;
            String nb = other.rule.DeveloperName == null ? '' : other.rule.DeveloperName;
            return na.compareTo(nb);
        }
    }

    /**
     * @description Evaluates assignment rules in memory and updates OwnerId only when a valid,
     *              eligible target Queue or active User exists. Performs bulk target resolution
     *              with at most 2 SOQL queries and zero DML inside loops.
     */
    public static List<AssignmentResult> evaluateAssignments(List<Lead> leads) {
        List<AssignmentResult> results = new List<AssignmentResult>();
        if (leads == null || leads.isEmpty()) {
            return results;
        }

        List<Lead_Assignment_Rule__mdt> activeRules = loadActiveRules();
        if (activeRules.isEmpty()) {
            for (Lead ld : leads) {
                results.add(new AssignmentResult(
                    ld.Id, false, ld.OwnerId, ld.OwnerId, null, 'No active assignment rules configured.'
                ));
            }
            return results;
        }

        // Bulk resolve all Queue and User targets referenced by active rules
        Set<String> queueNames = new Set<String>();
        Set<String> userKeys = new Set<String>();
        for (Lead_Assignment_Rule__mdt r : activeRules) {
            if (String.isBlank(r.Target_Developer_Name__c)) {
                continue;
            }
            String key = r.Target_Developer_Name__c.trim();
            if ('Queue'.equalsIgnoreCase(r.Target_Type__c)) {
                queueNames.add(key);
            } else if ('User'.equalsIgnoreCase(r.Target_Type__c)) {
                userKeys.add(key);
            }
        }

        Map<String, Id> queueMap = new Map<String, Id>();
        if (!queueNames.isEmpty()) {
            for (Group g : [
                SELECT Id, DeveloperName
                FROM Group
                WHERE Type = 'Queue' AND DeveloperName IN :queueNames
            ]) {
                queueMap.put(g.DeveloperName.toLowerCase(), g.Id);
            }
        }

        Map<String, Id> userMap = new Map<String, Id>();
        if (!userKeys.isEmpty()) {
            for (User u : [
                SELECT Id, Alias, Username
                FROM User
                WHERE IsActive = true
                  AND (Alias IN :userKeys OR Username IN :userKeys)
            ]) {
                if (String.isNotBlank(u.Alias)) {
                    userMap.put(u.Alias.toLowerCase(), u.Id);
                }
                if (String.isNotBlank(u.Username)) {
                    userMap.put(u.Username.toLowerCase(), u.Id);
                }
            }
        }

        for (Lead ld : leads) {
            Id previousOwner = ld.OwnerId;
            Lead_Assignment_Rule__mdt matchedRule = findMatchingRule(ld, activeRules);

            if (matchedRule == null) {
                results.add(new AssignmentResult(
                    ld.Id, false, previousOwner, previousOwner, null, 'No assignment rule matched lead criteria.'
                ));
                continue;
            }

            Id targetId = resolveTargetId(matchedRule, queueMap, userMap);
            if (targetId == null) {
                results.add(new AssignmentResult(
                    ld.Id, false, previousOwner, previousOwner, matchedRule.DeveloperName,
                    'Target ' + matchedRule.Target_Type__c + ' "' + matchedRule.Target_Developer_Name__c + '" was not found or is inactive.'
                ));
                continue;
            }

            if (previousOwner == targetId) {
                results.add(new AssignmentResult(
                    ld.Id, false, previousOwner, previousOwner, matchedRule.DeveloperName,
                    'Lead is already owned by the matched target.'
                ));
                continue;
            }

            ld.OwnerId = targetId;
            results.add(new AssignmentResult(
                ld.Id, true, previousOwner, targetId, matchedRule.DeveloperName, 'Assigned by rule.'
            ));
        }

        return results;
    }

    /**
     * @description Queries Leads, evaluates assignment rules, and updates only changed owners.
     */
    public static List<AssignmentResult> assignAndSave(Set<Id> leadIds) {
        if (leadIds == null || leadIds.isEmpty()) {
            return new List<AssignmentResult>();
        }

        List<Lead> leads = [
            SELECT Id, OwnerId, Region__c, Industry, LeadSource, Lead_Score__c
            FROM Lead
            WHERE Id IN :leadIds
            WITH USER_MODE
        ];

        List<AssignmentResult> results = evaluateAssignments(leads);
        Set<Id> changedIds = new Set<Id>();
        for (AssignmentResult res : results) {
            if (res.assigned && res.leadId != null) {
                changedIds.add(res.leadId);
            }
        }

        if (!changedIds.isEmpty()) {
            List<Lead> toUpdate = new List<Lead>();
            for (Lead ld : leads) {
                if (changedIds.contains(ld.Id)) {
                    toUpdate.add(ld);
                }
            }
            Database.update(toUpdate, AccessLevel.USER_MODE);
        }

        return results;
    }

    private static List<Lead_Assignment_Rule__mdt> loadActiveRules() {
        List<Lead_Assignment_Rule__mdt> source = (testRulesOverride != null)
            ? testRulesOverride
            : Lead_Assignment_Rule__mdt.getAll().values();

        List<RuleComparator> sortable = new List<RuleComparator>();
        for (Lead_Assignment_Rule__mdt r : source) {
            if (r != null && r.Is_Active__c == true) {
                sortable.add(new RuleComparator(r));
            }
        }
        sortable.sort();

        List<Lead_Assignment_Rule__mdt> ordered = new List<Lead_Assignment_Rule__mdt>();
        for (RuleComparator rc : sortable) {
            ordered.add(rc.rule);
        }
        return ordered;
    }

    private static Lead_Assignment_Rule__mdt findMatchingRule(Lead ld, List<Lead_Assignment_Rule__mdt> rules) {
        Decimal leadScore = ld.Lead_Score__c == null ? 0 : ld.Lead_Score__c;
        for (Lead_Assignment_Rule__mdt r : rules) {
            if (!matchesWildcard(r.Region__c, ld.Region__c)) {
                continue;
            }
            if (!matchesWildcard(r.Industry__c, ld.Industry)) {
                continue;
            }
            if (!matchesWildcard(r.Lead_Source__c, ld.LeadSource)) {
                continue;
            }
            if (r.Min_Score__c != null && leadScore < r.Min_Score__c) {
                continue;
            }
            return r;
        }
        return null;
    }

    private static Boolean matchesWildcard(String ruleVal, String leadVal) {
        if (String.isBlank(ruleVal) || ruleVal.trim().equalsIgnoreCase('Global')) {
            return true;
        }
        if (String.isBlank(leadVal)) {
            return false;
        }
        return ruleVal.trim().equalsIgnoreCase(leadVal.trim());
    }

    private static Id resolveTargetId(
        Lead_Assignment_Rule__mdt rule,
        Map<String, Id> queueMap,
        Map<String, Id> userMap
    ) {
        if (String.isBlank(rule.Target_Developer_Name__c)) {
            return null;
        }
        String key = rule.Target_Developer_Name__c.trim().toLowerCase();
        if ('Queue'.equalsIgnoreCase(rule.Target_Type__c)) {
            return queueMap.get(key);
        }
        if ('User'.equalsIgnoreCase(rule.Target_Type__c)) {
            return userMap.get(key);
        }
        return null;
    }
}
