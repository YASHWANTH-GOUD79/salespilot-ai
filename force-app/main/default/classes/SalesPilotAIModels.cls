/**
 * @description Typed request/response DTOs for SalesPilot AI providers.
 *              Preserves both requestedModel and returnedModel identifiers.
 *              Never exposes reasoning_content, API keys, or raw HTTP headers.
 */
public class SalesPilotAIModels {

    public class AIRequest {
        @AuraEnabled public String prompt;
        @AuraEnabled public String featureName;
        @AuraEnabled public String relatedObjectType;
        @AuraEnabled public Integer maxTokens;
        @AuraEnabled public Boolean enableThinking;
        public String correlationId;

        public AIRequest() {
            this.maxTokens = 1024;
            this.enableThinking = false;
            this.featureName = 'Lead Analysis';
            this.relatedObjectType = 'Lead';
            this.correlationId = String.valueOf(Crypto.getRandomLong()).replace('-', '');
        }
    }

    public class AIResponse {
        @AuraEnabled public Boolean success = false;
        @AuraEnabled public String status = 'Error';
        @AuraEnabled public String providerName;
        @AuraEnabled public String requestedModel;
        @AuraEnabled public String returnedModel;
        @AuraEnabled public String content;
        @AuraEnabled public String finishReason;
        @AuraEnabled public Integer httpStatusCode;
        @AuraEnabled public Integer latencyMs = 0;
        @AuraEnabled public Integer promptTokens = 0;
        @AuraEnabled public Integer completionTokens = 0;
        @AuraEnabled public Integer totalTokens = 0;
        @AuraEnabled public Boolean fallbackUsed = false;
        @AuraEnabled public String errorCode;
        @AuraEnabled public String errorMessage;
        @AuraEnabled public String correlationId;
        public Boolean reasoningContentPresent = false;
    }
}
