/**
 * @description NVIDIA Nemotron provider adapter implementing SalesPilotAIProvider.
 *              Uses modern Salesforce Named Credentials (no hardcoded keys or URLs).
 *              Non-streaming single attempt only (no automatic retries).
 */
public with sharing class SalesPilotNvidiaAIProvider implements SalesPilotAIProvider {

    public SalesPilotAIModels.AIResponse generate(
        SalesPilotAIModels.AIRequest request,
        AI_Configuration__mdt config
    ) {
        SalesPilotAIModels.AIResponse res = new SalesPilotAIModels.AIResponse();
        res.providerName = SalesPilotAIConfigurationService.PROVIDER_NVIDIA;
        res.requestedModel = config == null ? null : config.Model_Name__c;
        res.correlationId = request == null ? null : request.correlationId;

        if (config == null || String.isBlank(config.Named_Credential__c) || String.isBlank(config.Model_Name__c)) {
            res.status = 'Error';
            res.errorCode = 'CONFIG_INCOMPLETE';
            res.errorMessage = 'NVIDIA Named Credential or model name is not configured.';
            return res;
        }

        String endpointPath = String.isBlank(config.Endpoint_Path__c) ? '/chat/completions' : config.Endpoint_Path__c.trim();
        if (!endpointPath.startsWith('/')) {
            endpointPath = '/' + endpointPath;
        }
        String endpoint = 'callout:' + config.Named_Credential__c.trim() + endpointPath;

        Integer maxTokens = SalesPilotAIConfigurationService.sanitizeMaxTokens(request.maxTokens);
        Boolean enableThinking = request.enableThinking == true;

        Map<String, Object> payload = new Map<String, Object>{
            'model' => config.Model_Name__c.trim(),
            'messages' => new List<Object>{
                new Map<String, Object>{
                    'role' => 'user',
                    'content' => request.prompt
                }
            },
            'max_tokens' => maxTokens,
            'temperature' => 0,
            'stream' => false,
            'chat_template_kwargs' => new Map<String, Object>{
                'enable_thinking' => enableThinking
            }
        };

        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('POST');
        req.setTimeout(SalesPilotAIConfigurationService.getTimeoutMs(config));
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Accept', 'application/json');
        req.setBody(JSON.serialize(payload));

        Long startMs = System.currentTimeMillis();
        HttpResponse httpRes;
        try {
            httpRes = new Http().send(req);
        } catch (CalloutException ce) {
            res.latencyMs = (Integer) (System.currentTimeMillis() - startMs);
            res.status = 'Error';
            res.errorCode = 'CALLOUT_EXCEPTION';
            res.errorMessage = 'Unable to reach AI provider within the configured timeout.';
            return res;
        }

        Integer latencyMs = (Integer) (System.currentTimeMillis() - startMs);
        Integer statusCode = httpRes.getStatusCode();

        if (statusCode == 200) {
            return SalesPilotAIResponseValidator.validate(
                httpRes.getBody(),
                statusCode,
                res.providerName,
                res.requestedModel,
                res.correlationId,
                latencyMs
            );
        }

        res.httpStatusCode = statusCode;
        res.latencyMs = latencyMs;
        res.status = (statusCode == 429) ? 'Rate Limited' : 'Error';
        res.errorCode = 'HTTP_' + String.valueOf(statusCode);
        res.errorMessage = mapHttpError(statusCode);
        return res;
    }

    private static String mapHttpError(Integer code) {
        if (code == 401) {
            return 'AI provider authentication failed. Verify the External Credential secret.';
        }
        if (code == 403) {
            return 'AI provider denied access to the configured model.';
        }
        if (code == 404) {
            return 'AI provider endpoint or model was not found.';
        }
        if (code == 429) {
            return 'AI provider rate limit reached. Please try again later.';
        }
        if (code >= 500 && code <= 599) {
            return 'AI provider is temporarily unavailable.';
        }
        return 'AI provider returned an unexpected HTTP status.';
    }
}
