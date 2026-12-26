/**
 * @description Server-side AI daily budget enforcement and non-PII telemetry logging.
 *              Stores ONLY metadata (provider, feature, status, HTTP code, latency,
 *              token count, error category, correlation ID).
 *              NEVER stores API keys, prompts, completion text, or CRM PII.
 */
public with sharing class SalesPilotAIUsageService {

    /**
     * @description Returns true when today's external AI usage is below the daily budget.
     */
    public static Boolean hasRemainingBudget(Integer dailyLimit) {
        Integer safeLimit = (dailyLimit == null || dailyLimit <= 0)
            ? SalesPilotAIConfigurationService.DEFAULT_DAILY_LIMIT
            : dailyLimit;
        return new UsageLogger().countTodayExternalCalls() < safeLimit;
    }

    public static Integer getTodayExternalCallCount() {
        return new UsageLogger().countTodayExternalCalls();
    }

    /**
     * @description Inserts a sanitized telemetry row into AI_Usage_Log__c.
     */
    public static void logUsage(SalesPilotAIModels.AIRequest req, SalesPilotAIModels.AIResponse res) {
        if (res == null) {
            return;
        }
        String feature = sanitizeFeature(req == null ? null : req.featureName);
        String status = sanitizeStatus(res.status);
        String objType = (req == null || String.isBlank(req.relatedObjectType)) ? 'Analytics' : req.relatedObjectType.left(40);
        String provider = String.isBlank(res.providerName) ? 'RuleFallback' : res.providerName.left(60);
        String errorCode = buildErrorCode(res);

        AI_Usage_Log__c entry = new AI_Usage_Log__c(
            Requested_By__c = UserInfo.getUserId(),
            Provider_Name__c = provider,
            Feature_Name__c = feature,
            Request_Status__c = status,
            Http_Status_Code__c = res.httpStatusCode,
            Latency_Ms__c = res.latencyMs == null ? 0 : res.latencyMs,
            Tokens_Used__c = res.totalTokens == null ? 0 : res.totalTokens,
            Fallback_Used__c = res.fallbackUsed == true,
            Error_Code__c = errorCode == null ? null : errorCode.left(100),
            Related_Object_Type__c = objType,
            Correlation_Id__c = String.isBlank(res.correlationId) ? null : res.correlationId.left(64)
        );
        new UsageLogger().insertLog(entry);
    }

    private static String buildErrorCode(SalesPilotAIModels.AIResponse res) {
        if (String.isNotBlank(res.errorCode)) {
            return res.errorCode;
        }
        if (res.success && String.isNotBlank(res.returnedModel) && res.returnedModel != res.requestedModel) {
            return 'MODEL_ALIAS:' + res.returnedModel.left(80);
        }
        return null;
    }

    @TestVisible
    private static String sanitizeFeature(String feature) {
        if (String.isBlank(feature)) {
            return 'Lead Analysis';
        }
        String trimmed = feature.trim();
        Map<String, String> aliasMap = new Map<String, String>{
            'Follow-Up Guidance' => 'Next Action',
            'Analytics Summary' => 'Performance Summary',
            'General Sales' => 'Customer Summary'
        };
        if (aliasMap.containsKey(trimmed)) {
            return aliasMap.get(trimmed);
        }
        Set<String> valid = new Set<String>{
            'Lead Analysis', 'Customer Summary', 'Email Draft',
            'Next Action', 'Objection Analysis', 'Opportunity Risk', 'Performance Summary'
        };
        return valid.contains(trimmed) ? trimmed : 'Lead Analysis';
    }

    private static String sanitizeStatus(String status) {
        Set<String> valid = new Set<String>{
            'Success', 'Fallback', 'Rate Limited', 'Validation Failed', 'Error', 'Disabled'
        };
        return valid.contains(status) ? status : 'Error';
    }

    /**
     * @description Strictly private helper scoped ONLY to counting today's external AI calls
     *              (for org-wide free-tier budget enforcement) and inserting sanitized telemetry.
     */
    private without sharing class UsageLogger {
        public Integer countTodayExternalCalls() {
            return [
                SELECT COUNT()
                FROM AI_Usage_Log__c
                WHERE CreatedDate = TODAY
                  AND Fallback_Used__c = false
                  AND Request_Status__c NOT IN ('Disabled', 'Rate Limited')
                WITH SYSTEM_MODE
            ];
        }

        public void insertLog(AI_Usage_Log__c entry) {
            Database.insert(entry, false, AccessLevel.SYSTEM_MODE);
        }
    }
}
