/**
 * @description Reads and resolves AI_Configuration__mdt settings (zero SOQL via getAll()).
 *              External AI remains disabled by default unless an enabled config is active.
 */
public with sharing class SalesPilotAIConfigurationService {

    public static final String PROVIDER_NVIDIA = 'NVIDIA';
    public static final String PROVIDER_FALLBACK = 'RuleFallback';
    public static final Integer DEFAULT_DAILY_LIMIT = 40;
    public static final Integer DEFAULT_TIMEOUT_MS = 30000;
    public static final Integer DEFAULT_MAX_TOKENS = 1024;
    public static final Integer MAX_ALLOWED_TOKENS = 2048;

    @TestVisible
    private static List<AI_Configuration__mdt> testConfigOverride;

    /**
     * @description Returns the active enabled external AI configuration, or null if disabled.
     */
    public static AI_Configuration__mdt getActiveConfig() {
        List<AI_Configuration__mdt> configs = (testConfigOverride != null)
            ? testConfigOverride
            : AI_Configuration__mdt.getAll().values();

        for (AI_Configuration__mdt cfg : configs) {
            if (cfg != null && cfg.Is_Enabled__c == true && cfg.Provider_Name__c != PROVIDER_FALLBACK) {
                return cfg;
            }
        }
        return null;
    }

    public static Boolean isExternalAIEnabled() {
        return getActiveConfig() != null;
    }

    public static Integer getDailyLimit(AI_Configuration__mdt cfg) {
        if (cfg == null || cfg.Daily_Rate_Limit__c == null || cfg.Daily_Rate_Limit__c <= 0) {
            return DEFAULT_DAILY_LIMIT;
        }
        return cfg.Daily_Rate_Limit__c.intValue();
    }

    public static Integer getTimeoutMs(AI_Configuration__mdt cfg) {
        if (cfg == null || cfg.Timeout_Ms__c == null || cfg.Timeout_Ms__c <= 0) {
            return DEFAULT_TIMEOUT_MS;
        }
        return Math.min(60000, cfg.Timeout_Ms__c.intValue());
    }

    public static Integer sanitizeMaxTokens(Integer requestedTokens) {
        if (requestedTokens == null || requestedTokens <= 0) {
            return DEFAULT_MAX_TOKENS;
        }
        return Math.min(MAX_ALLOWED_TOKENS, requestedTokens);
    }

    public static SalesPilotAIProvider resolveProvider(AI_Configuration__mdt cfg) {
        if (cfg != null && cfg.Provider_Name__c == PROVIDER_NVIDIA) {
            return new SalesPilotNvidiaAIProvider();
        }
        return null;
    }
}
