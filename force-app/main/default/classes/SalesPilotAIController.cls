/**
 * @description Minimal, secure @AuraEnabled service boundary for SalesPilot AI provider calls.
 *              - Respects AI_Configuration__mdt.Is_Enabled__c (disabled by default)
 *              - Enforces server-side daily free-tier request budget (default 40/day)
 *              - Logs non-PII telemetry via SalesPilotAIUsageService
 *              - Never exposes credentials, reasoning_content, or stack traces
 *              - Does NOT fall back to any paid provider
 */
public with sharing class SalesPilotAIController {

    private static final Integer MAX_PROMPT_LENGTH = 4000;

    @AuraEnabled(cacheable=true)
    public static Boolean isAIEnabled() {
        return SalesPilotAIConfigurationService.isExternalAIEnabled();
    }

    @AuraEnabled
    public static SalesPilotAIModels.AIResponse runPrompt(
        String prompt,
        String featureName,
        String relatedObjectType,
        Integer maxTokens
    ) {
        if (String.isBlank(prompt)) {
            throw safeException('Prompt text is required.');
        }
        if (prompt.length() > MAX_PROMPT_LENGTH) {
            throw safeException('Prompt exceeds maximum allowed length.');
        }

        SalesPilotAIModels.AIRequest req = new SalesPilotAIModels.AIRequest();
        req.prompt = prompt.trim();
        req.featureName = String.isBlank(featureName) ? 'Lead Analysis' : featureName;
        req.relatedObjectType = String.isBlank(relatedObjectType) ? 'Analytics' : relatedObjectType;
        req.maxTokens = SalesPilotAIConfigurationService.sanitizeMaxTokens(maxTokens);
        req.enableThinking = false;

        AI_Configuration__mdt cfg = SalesPilotAIConfigurationService.getActiveConfig();
        if (cfg == null) {
            SalesPilotAIModels.AIResponse disabled = new SalesPilotAIModels.AIResponse();
            disabled.status = 'Disabled';
            disabled.providerName = SalesPilotAIConfigurationService.PROVIDER_FALLBACK;
            disabled.fallbackUsed = true;
            disabled.errorCode = 'AI_DISABLED';
            disabled.errorMessage = 'External AI is disabled by configuration. Core CRM features remain available.';
            disabled.correlationId = req.correlationId;
            SalesPilotAIUsageService.logUsage(req, disabled);
            return disabled;
        }

        Integer dailyLimit = SalesPilotAIConfigurationService.getDailyLimit(cfg);
        if (!SalesPilotAIUsageService.hasRemainingBudget(dailyLimit)) {
            SalesPilotAIModels.AIResponse limited = new SalesPilotAIModels.AIResponse();
            limited.status = 'Rate Limited';
            limited.providerName = cfg.Provider_Name__c;
            limited.requestedModel = cfg.Model_Name__c;
            limited.fallbackUsed = true;
            limited.errorCode = 'DAILY_LIMIT_REACHED';
            limited.errorMessage = 'Daily AI request budget (' + dailyLimit + ') reached. Please try again tomorrow.';
            limited.correlationId = req.correlationId;
            SalesPilotAIUsageService.logUsage(req, limited);
            return limited;
        }

        SalesPilotAIProvider provider = SalesPilotAIConfigurationService.resolveProvider(cfg);
        if (provider == null) {
            SalesPilotAIModels.AIResponse missing = new SalesPilotAIModels.AIResponse();
            missing.status = 'Error';
            missing.providerName = cfg.Provider_Name__c;
            missing.errorCode = 'UNSUPPORTED_PROVIDER';
            missing.errorMessage = 'Configured AI provider adapter is not available.';
            missing.correlationId = req.correlationId;
            SalesPilotAIUsageService.logUsage(req, missing);
            return missing;
        }

        SalesPilotAIModels.AIResponse response = provider.generate(req, cfg);
        SalesPilotAIUsageService.logUsage(req, response);
        return response;
    }

    private static AuraHandledException safeException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
