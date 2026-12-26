/**
 * @description Strictly validates OpenAI-compatible chat/completions JSON responses.
 *              - Captures returned model identifier separately from requested model.
 *              - Extracts token usage metrics when present.
 *              - Rejects empty content and finish_reason='length' with empty content.
 *              - Checks reasoning_content presence internally without ever exposing its text.
 */
public with sharing class SalesPilotAIResponseValidator {

    public static SalesPilotAIModels.AIResponse validate(
        String rawBody,
        Integer httpStatusCode,
        String providerName,
        String requestedModel,
        String correlationId,
        Integer latencyMs
    ) {
        SalesPilotAIModels.AIResponse res = new SalesPilotAIModels.AIResponse();
        res.providerName = providerName;
        res.requestedModel = requestedModel;
        res.httpStatusCode = httpStatusCode;
        res.correlationId = correlationId;
        res.latencyMs = latencyMs == null ? 0 : latencyMs;

        if (String.isBlank(rawBody)) {
            return fail(res, 'Validation Failed', 'EMPTY_BODY', 'AI provider returned an empty response body.');
        }

        Object parsed;
        try {
            parsed = JSON.deserializeUntyped(rawBody);
        } catch (JSONException je) {
            return fail(res, 'Validation Failed', 'INVALID_JSON', 'AI provider returned malformed JSON.');
        }

        if (!(parsed instanceof Map<String, Object>)) {
            return fail(res, 'Validation Failed', 'INVALID_SCHEMA', 'AI response root must be a JSON object.');
        }

        Map<String, Object> root = (Map<String, Object>) parsed;
        if (root.containsKey('model') && root.get('model') instanceof String) {
            res.returnedModel = (String) root.get('model');
        }

        extractUsage(root, res);

        Object choicesObj = root.get('choices');
        if (!(choicesObj instanceof List<Object>)) {
            return fail(res, 'Validation Failed', 'MISSING_CHOICES', 'AI response is missing choices array.');
        }
        List<Object> choices = (List<Object>) choicesObj;
        if (choices.isEmpty() || !(choices[0] instanceof Map<String, Object>)) {
            return fail(res, 'Validation Failed', 'EMPTY_CHOICES', 'AI response returned no completion choices.');
        }

        Map<String, Object> firstChoice = (Map<String, Object>) choices[0];
        if (firstChoice.containsKey('finish_reason') && firstChoice.get('finish_reason') instanceof String) {
            res.finishReason = (String) firstChoice.get('finish_reason');
        }

        Object msgObj = firstChoice.get('message');
        if (!(msgObj instanceof Map<String, Object>)) {
            return fail(res, 'Validation Failed', 'MISSING_MESSAGE', 'AI response choice is missing message object.');
        }
        Map<String, Object> msg = (Map<String, Object>) msgObj;

        // Track reasoning_content presence internally ONLY — never expose reasoning text
        if (msg.get('reasoning_content') instanceof String) {
            String reasoning = (String) msg.get('reasoning_content');
            res.reasoningContentPresent = String.isNotBlank(reasoning);
        }

        String content = (msg.get('content') instanceof String) ? ((String) msg.get('content')).trim() : null;
        if (String.isBlank(content)) {
            if (res.finishReason == 'length') {
                return fail(res, 'Validation Failed', 'LENGTH_EXHAUSTED', 'AI token budget exhausted before a final answer was produced.');
            }
            return fail(res, 'Validation Failed', 'EMPTY_CONTENT', 'AI provider returned empty completion content.');
        }

        res.success = true;
        res.status = 'Success';
        res.content = content;
        return res;
    }

    private static void extractUsage(Map<String, Object> root, SalesPilotAIModels.AIResponse res) {
        Object usageObj = root.get('usage');
        if (!(usageObj instanceof Map<String, Object>)) {
            return;
        }
        Map<String, Object> usage = (Map<String, Object>) usageObj;
        res.promptTokens = toInt(usage.get('prompt_tokens'));
        res.completionTokens = toInt(usage.get('completion_tokens'));
        res.totalTokens = toInt(usage.get('total_tokens'));
    }

    private static Integer toInt(Object val) {
        if (val == null) {
            return 0;
        }
        if (val instanceof Integer) {
            return (Integer) val;
        }
        if (val instanceof Decimal) {
            return ((Decimal) val).intValue();
        }
        return 0;
    }

    private static SalesPilotAIModels.AIResponse fail(
        SalesPilotAIModels.AIResponse res,
        String status,
        String errorCode,
        String message
    ) {
        res.success = false;
        res.status = status;
        res.errorCode = errorCode;
        res.errorMessage = message;
        return res;
    }
}
