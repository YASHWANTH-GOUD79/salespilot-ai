@IsTest
private class SalesPilotAIIntegrationTest {

    private class MockHttp implements HttpCalloutMock {
        private Integer statusCode;
        private String body;
        private Boolean throwCallout;

        MockHttp(Integer statusCode, String body) {
            this.statusCode = statusCode;
            this.body = body;
            this.throwCallout = false;
        }

        MockHttp(Boolean throwCallout) {
            this.throwCallout = throwCallout;
        }

        public HttpResponse respond(HttpRequest req) {
            if (this.throwCallout) {
                throw new CalloutException('Simulated timeout');
            }
            // Verify request sends chat_template_kwargs.enable_thinking = false and non-streaming
            System.assert(req.getBody().contains('"stream":false'), 'Must be non-streaming');
            System.assert(req.getBody().contains('"enable_thinking":false'), 'Thinking must be disabled for simple prompts');

            HttpResponse res = new HttpResponse();
            res.setStatusCode(this.statusCode);
            res.setHeader('Content-Type', 'application/json');
            res.setBody(this.body);
            return res;
        }
    }

    private static AI_Configuration__mdt enabledNvidiaConfig(Integer dailyLimit) {
        return new AI_Configuration__mdt(
            DeveloperName = 'Test_NVIDIA',
            Provider_Name__c = 'NVIDIA',
            Named_Credential__c = 'SalesPilot_NVIDIA_API',
            Model_Name__c = 'nvidia/nemotron-3.5-super-vl-120b-a12b',
            Endpoint_Path__c = '/chat/completions',
            Timeout_Ms__c = 30000,
            Max_Retries__c = 0,
            Daily_Rate_Limit__c = dailyLimit,
            Is_Enabled__c = true,
            Fallback_Enabled__c = true
        );
    }

    @IsTest
    static void testHttp200SuccessAliasModelTokensAndHiddenReasoning() {
        SalesPilotAIConfigurationService.testConfigOverride = new List<AI_Configuration__mdt>{ enabledNvidiaConfig(40) };
        String body = '{"model":"private/nvidia/nemotron-3.5-120b-a12b","choices":[{"finish_reason":"stop","message":{"content":"Conversion rate is 25%.","reasoning_content":"SECRET INTERNAL REASONING"}}],"usage":{"prompt_tokens":32,"completion_tokens":18,"total_tokens":50}}';
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, body));

        Test.startTest();
        System.assertEquals(true, SalesPilotAIController.isAIEnabled());
        SalesPilotAIModels.AIResponse res = SalesPilotAIController.runPrompt(
            'Synthetic sales team test.', 'Lead Analysis', 'Lead', 512
        );
        Test.stopTest();
        SalesPilotAIConfigurationService.testConfigOverride = null;

        System.assertEquals(true, res.success);
        System.assertEquals('Success', res.status);
        System.assertEquals(200, res.httpStatusCode);
        System.assertEquals('nvidia/nemotron-3.5-super-vl-120b-a12b', res.requestedModel);
        System.assertEquals('private/nvidia/nemotron-3.5-120b-a12b', res.returnedModel);
        System.assertEquals('Conversion rate is 25%.', res.content);
        System.assertEquals('stop', res.finishReason);
        System.assertEquals(32, res.promptTokens);
        System.assertEquals(18, res.completionTokens);
        System.assertEquals(50, res.totalTokens);
        System.assertEquals(true, res.reasoningContentPresent);
        System.assert(!res.content.contains('SECRET INTERNAL'), 'Reasoning content must never leak into content');

        AI_Usage_Log__c log = [SELECT Provider_Name__c, Request_Status__c, Tokens_Used__c, Error_Code__c FROM AI_Usage_Log__c LIMIT 1];
        System.assertEquals('NVIDIA', log.Provider_Name__c);
        System.assertEquals('Success', log.Request_Status__c);
        System.assertEquals(50, log.Tokens_Used__c.intValue());
        System.assert(log.Error_Code__c.startsWith('MODEL_ALIAS:'), 'Should log returned model alias');
    }

    @IsTest
    static void testEmptyContentLengthExhaustionMissingChoicesAndInvalidJson() {
        Test.startTest();
        SalesPilotAIModels.AIResponse emptyLen = SalesPilotAIResponseValidator.validate(
            '{"model":"m","choices":[{"finish_reason":"length","message":{"content":"","reasoning_content":"abc"}}]}',
            200, 'NVIDIA', 'req-m', 'c1', 100
        );
        System.assertEquals(false, emptyLen.success);
        System.assertEquals('LENGTH_EXHAUSTED', emptyLen.errorCode);
        System.assertEquals(true, emptyLen.reasoningContentPresent);

        SalesPilotAIModels.AIResponse emptyStop = SalesPilotAIResponseValidator.validate(
            '{"model":"m","choices":[{"finish_reason":"stop","message":{"content":"   "}}]}',
            200, 'NVIDIA', 'req-m', 'c2', 100
        );
        System.assertEquals('EMPTY_CONTENT', emptyStop.errorCode);

        SalesPilotAIModels.AIResponse noChoices = SalesPilotAIResponseValidator.validate(
            '{"model":"m"}', 200, 'NVIDIA', 'req-m', 'c3', 100
        );
        System.assertEquals('MISSING_CHOICES', noChoices.errorCode);

        SalesPilotAIModels.AIResponse badJson = SalesPilotAIResponseValidator.validate(
            '{bad json', 200, 'NVIDIA', 'req-m', 'c4', 100
        );
        System.assertEquals('INVALID_JSON', badJson.errorCode);

        SalesPilotAIModels.AIResponse emptyBody = SalesPilotAIResponseValidator.validate(
            '', 200, 'NVIDIA', 'req-m', 'c5', 100
        );
        System.assertEquals('EMPTY_BODY', emptyBody.errorCode);
        Test.stopTest();
    }

    @IsTest
    static void testHttpErrorCodesAndTimeout() {
        AI_Configuration__mdt cfg = enabledNvidiaConfig(40);
        SalesPilotNvidiaAIProvider provider = new SalesPilotNvidiaAIProvider();
        SalesPilotAIModels.AIRequest req = new SalesPilotAIModels.AIRequest();
        req.prompt = 'Synthetic HTTP error test';

        Test.startTest();
        for (Integer code : new List<Integer>{ 401, 403, 404, 429, 500, 503 }) {
            Test.setMock(HttpCalloutMock.class, new MockHttp(code, '{"error":"fail"}'));
            SalesPilotAIModels.AIResponse r = provider.generate(req, cfg);
            System.assertEquals(false, r.success);
            System.assertEquals('HTTP_' + code, r.errorCode);
            if (code == 429) {
                System.assertEquals('Rate Limited', r.status);
            }
        }
        Test.setMock(HttpCalloutMock.class, new MockHttp(true));
        SalesPilotAIModels.AIResponse timeoutRes = provider.generate(req, cfg);
        System.assertEquals('CALLOUT_EXCEPTION', timeoutRes.errorCode);
        Test.stopTest();
    }

    @IsTest
    static void testDisabledByDefaultAndDailyBudgetEnforcement() {
        // 1. Default org metadata has external AI disabled
        Test.startTest();
        System.assertEquals(false, SalesPilotAIController.isAIEnabled(), 'External AI must be disabled by default');
        SalesPilotAIModels.AIResponse disabledRes = SalesPilotAIController.runPrompt('Synthetic', 'Lead Analysis', 'Lead', 128);
        System.assertEquals(false, disabledRes.success);
        System.assertEquals('Disabled', disabledRes.status);
        System.assertEquals('AI_DISABLED', disabledRes.errorCode);

        // 2. Enforce daily budget limit = 1
        insert new AI_Usage_Log__c(
            Requested_By__c = UserInfo.getUserId(),
            Provider_Name__c = 'NVIDIA',
            Feature_Name__c = 'Lead Analysis',
            Request_Status__c = 'Success',
            Fallback_Used__c = false
        );
        SalesPilotAIConfigurationService.testConfigOverride = new List<AI_Configuration__mdt>{ enabledNvidiaConfig(1) };
        SalesPilotAIModels.AIResponse limitedRes = SalesPilotAIController.runPrompt('Over budget', 'Lead Analysis', 'Lead', 128);
        SalesPilotAIConfigurationService.testConfigOverride = null;

        System.assertEquals(false, limitedRes.success);
        System.assertEquals('Rate Limited', limitedRes.status);
        System.assertEquals('DAILY_LIMIT_REACHED', limitedRes.errorCode);
        Test.stopTest();
    }

    @IsTest
    static void testInputValidationGuards() {
        Boolean threw = false;
        try {
            SalesPilotAIController.runPrompt('   ', 'Lead Analysis', 'Lead', 128);
        } catch (AuraHandledException e) {
            threw = true;
        }
        System.assertEquals(true, threw, 'Blank prompt must be rejected');

        threw = false;
        try {
            SalesPilotAIController.runPrompt('x'.repeat(4001), 'Lead Analysis', 'Lead', 128);
        } catch (AuraHandledException e) {
            threw = true;
        }
        System.assertEquals(true, threw, 'Oversized prompt must be rejected');
    }

    @IsTest
    static void testFeatureTelemetryMappings() {
        // Canonical picklist values preserved
        System.assertEquals('Lead Analysis', SalesPilotAIUsageService.sanitizeFeature('Lead Analysis'));
        System.assertEquals('Customer Summary', SalesPilotAIUsageService.sanitizeFeature('Customer Summary'));
        System.assertEquals('Email Draft', SalesPilotAIUsageService.sanitizeFeature('Email Draft'));
        System.assertEquals('Next Action', SalesPilotAIUsageService.sanitizeFeature('Next Action'));
        System.assertEquals('Objection Analysis', SalesPilotAIUsageService.sanitizeFeature('Objection Analysis'));
        System.assertEquals('Opportunity Risk', SalesPilotAIUsageService.sanitizeFeature('Opportunity Risk'));
        System.assertEquals('Performance Summary', SalesPilotAIUsageService.sanitizeFeature('Performance Summary'));

        // LWC feature names mapped cleanly to canonical values
        System.assertEquals('Next Action', SalesPilotAIUsageService.sanitizeFeature('Follow-Up Guidance'));
        System.assertEquals('Performance Summary', SalesPilotAIUsageService.sanitizeFeature('Analytics Summary'));
        System.assertEquals('Customer Summary', SalesPilotAIUsageService.sanitizeFeature('General Sales'));

        // Whitespace, blank, and unknown values fall back safely
        System.assertEquals('Next Action', SalesPilotAIUsageService.sanitizeFeature('  Follow-Up Guidance  '));
        System.assertEquals('Lead Analysis', SalesPilotAIUsageService.sanitizeFeature(null));
        System.assertEquals('Lead Analysis', SalesPilotAIUsageService.sanitizeFeature('   '));
        System.assertEquals('Lead Analysis', SalesPilotAIUsageService.sanitizeFeature('Unknown Feature'));
    }
}
