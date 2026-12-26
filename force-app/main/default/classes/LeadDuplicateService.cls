/**
 * @description Bulk-safe potential duplicate detection service for Lead records.
 *              Matching criteria (never merges or deletes records):
 *              1. Exact normalized Email match (lowercased, trimmed).
 *              2. Normalized Company + normalized Phone match (digits only, >= 7 digits).
 *              Ignores weak single-field matches (e.g., Company alone or short phone strings).
 */
public with sharing class LeadDuplicateService {

    private static final Integer MIN_PHONE_DIGITS = 7;

    /**
     * @description Explicit duplicate match result for callers and UI.
     */
    public class DuplicateMatch {
        @AuraEnabled public Id leadId;
        @AuraEnabled public Id matchedLeadId;
        @AuraEnabled public String matchReason;
        @AuraEnabled public Boolean isDuplicate;

        public DuplicateMatch(Id leadId, Id matchedLeadId, String matchReason) {
            this.leadId = leadId;
            this.matchedLeadId = matchedLeadId;
            this.matchReason = matchReason;
            this.isDuplicate = (matchedLeadId != null);
        }
    }

    /**
     * @description Evaluates Leads in memory against both existing org Leads (single SOQL)
     *              and siblings within the same input batch. Sets Duplicate_Flag__c.
     *              Does NOT perform DML or merge/delete records.
     * @param leads List of Lead records to check.
     * @return Map of input index -> DuplicateMatch list.
     */
    public static List<DuplicateMatch> flagDuplicates(List<Lead> leads) {
        List<DuplicateMatch> matches = new List<DuplicateMatch>();
        if (leads == null || leads.isEmpty()) {
            return matches;
        }

        Set<String> candidateEmails = new Set<String>();
        Set<String> candidateCompanies = new Set<String>();
        Set<Id> inputIds = new Set<Id>();

        for (Lead ld : leads) {
            if (ld == null) {
                continue;
            }
            if (ld.Id != null) {
                inputIds.add(ld.Id);
            }
            String normEmail = normalizeEmail(ld.Email);
            if (String.isNotBlank(normEmail)) {
                candidateEmails.add(normEmail);
            }
            String normCompany = normalizeText(ld.Company);
            String normPhone = normalizePhone(ld.Phone);
            if (String.isNotBlank(normCompany) && String.isNotBlank(normPhone)) {
                candidateCompanies.add(ld.Company.trim());
            }
        }

        Map<String, List<Lead>> byEmail = new Map<String, List<Lead>>();
        Map<String, List<Lead>> byCompanyPhone = new Map<String, List<Lead>>();

        if (!candidateEmails.isEmpty() || !candidateCompanies.isEmpty()) {
            List<Lead> existingLeads = [
                SELECT Id, Email, Company, Phone, IsConverted
                FROM Lead
                WHERE IsConverted = false
                  AND (Email IN :candidateEmails OR Company IN :candidateCompanies)
                WITH USER_MODE
                LIMIT 2000
            ];

            for (Lead ex : existingLeads) {
                String eKey = normalizeEmail(ex.Email);
                if (String.isNotBlank(eKey)) {
                    if (!byEmail.containsKey(eKey)) {
                        byEmail.put(eKey, new List<Lead>());
                    }
                    byEmail.get(eKey).add(ex);
                }
                String cpKey = buildCompanyPhoneKey(ex.Company, ex.Phone);
                if (String.isNotBlank(cpKey)) {
                    if (!byCompanyPhone.containsKey(cpKey)) {
                        byCompanyPhone.put(cpKey, new List<Lead>());
                    }
                    byCompanyPhone.get(cpKey).add(ex);
                }
            }
        }

        // Also track keys seen inside the incoming batch (for in-batch duplicates)
        Set<String> batchEmailsSeen = new Set<String>();
        Set<String> batchCompanyPhoneSeen = new Set<String>();

        for (Lead ld : leads) {
            if (ld == null) {
                continue;
            }
            ld.Duplicate_Flag__c = false;
            String eKey = normalizeEmail(ld.Email);
            String cpKey = buildCompanyPhoneKey(ld.Company, ld.Phone);

            Boolean matched = false;
            Id matchedId = null;
            String reason = null;

            if (String.isNotBlank(eKey) && byEmail.containsKey(eKey)) {
                for (Lead ex : byEmail.get(eKey)) {
                    if (ex.Id != ld.Id) {
                        matched = true;
                        matchedId = ex.Id;
                        reason = 'Exact Email Match';
                        break;
                    }
                }
            }

            if (!matched && String.isNotBlank(cpKey) && byCompanyPhone.containsKey(cpKey)) {
                for (Lead ex : byCompanyPhone.get(cpKey)) {
                    if (ex.Id != ld.Id) {
                        matched = true;
                        matchedId = ex.Id;
                        reason = 'Company and Phone Match';
                        break;
                    }
                }
            }

            // Detect duplicate within the same unsaved batch
            if (!matched && String.isNotBlank(eKey) && batchEmailsSeen.contains(eKey)) {
                matched = true;
                reason = 'In-Batch Duplicate Email';
            } else if (!matched && String.isNotBlank(cpKey) && batchCompanyPhoneSeen.contains(cpKey)) {
                matched = true;
                reason = 'In-Batch Duplicate Company and Phone';
            }

            if (String.isNotBlank(eKey)) {
                batchEmailsSeen.add(eKey);
            }
            if (String.isNotBlank(cpKey)) {
                batchCompanyPhoneSeen.add(cpKey);
            }

            if (matched) {
                ld.Duplicate_Flag__c = true;
                matches.add(new DuplicateMatch(ld.Id, matchedId, reason));
            }
        }

        return matches;
    }

    /**
     * @description Queries Leads by Id, flags duplicates, and persists Duplicate_Flag__c updates.
     */
    public static List<DuplicateMatch> checkAndSave(Set<Id> leadIds) {
        if (leadIds == null || leadIds.isEmpty()) {
            return new List<DuplicateMatch>();
        }
        List<Lead> leads = [
            SELECT Id, Email, Company, Phone, Duplicate_Flag__c
            FROM Lead
            WHERE Id IN :leadIds
            WITH USER_MODE
        ];
        List<DuplicateMatch> results = flagDuplicates(leads);
        if (!leads.isEmpty()) {
            Database.update(leads, AccessLevel.USER_MODE);
        }
        return results;
    }

    @TestVisible
    private static String normalizeEmail(String email) {
        if (String.isBlank(email)) {
            return null;
        }
        return email.trim().toLowerCase();
    }

    @TestVisible
    private static String normalizePhone(String phone) {
        if (String.isBlank(phone)) {
            return null;
        }
        String digits = phone.replaceAll('[^0-9]', '');
        if (digits.length() < MIN_PHONE_DIGITS) {
            return null;
        }
        return digits;
    }

    @TestVisible
    private static String normalizeText(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        return value.trim().toLowerCase().replaceAll('\\s+', ' ');
    }

    private static String buildCompanyPhoneKey(String company, String phone) {
        String nc = normalizeText(company);
        String np = normalizePhone(phone);
        if (String.isBlank(nc) || String.isBlank(np)) {
            return null;
        }
        return nc + '|' + np;
    }
}
