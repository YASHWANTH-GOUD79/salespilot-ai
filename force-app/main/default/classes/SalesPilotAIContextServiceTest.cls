@IsTest
private class SalesPilotAIContextServiceTest {

    private static User createUser(String profileName, String permSetName, String aliasPrefix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String key = aliasPrefix + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'Ctx', LastName = 'User', Email = key, Username = key,
            Alias = aliasPrefix.left(8), TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US', EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US', ProfileId = p.Id
        );
        insert u;
        if (String.isNotBlank(permSetName)) {
            PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = :permSetName LIMIT 1];
            insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        }
        return u;
    }

    @IsTest
    static void testAuthorizedContextsExcludePii() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'ctxadm');
        System.runAs(admin) {
            Lead ld = new Lead(
                FirstName = 'SecretFirst', LastName = 'SecretLast', Company = 'SecretCorpXYZ',
                Email = 'secret.pii@example.com', Phone = '5559998888',
                Industry = 'Technology', Region__c = 'North', LeadSource = 'Web',
                Budget_Fit__c = 'High', Customer_Interest__c = 'High',
                Purchase_Timeline__c = 'Immediate', Engagement_Count__c = 5, OwnerId = admin.Id
            );
            insert ld;

            Opportunity opp = new Opportunity(
                Name = 'SecretDealName99', StageName = 'Proposal/Price Quote',
                Amount = 50000, Probability = 60, CloseDate = Date.today().addDays(10),
                OwnerId = admin.Id
            );
            insert opp;

            insert new List<Sales_Interaction__c>{
                new Sales_Interaction__c(Lead__c = ld.Id, Opportunity__c = opp.Id, Interaction_Type__c = 'Demo', Interaction_Date__c = Datetime.now(), Outcome__c = 'Positive', Sentiment__c = 'Positive')
            };

            insert new Task(
                WhoId = ld.Id, OwnerId = admin.Id,
                Subject = FollowUpService.TASK_SUBJECT_PREFIX + 'SecretCorpXYZ',
                Status = 'Not Started', Priority = 'High',
                Follow_Up_Due_At__c = Datetime.now().addHours(-2)
            );

            Test.startTest();
            SalesPilotAIContextService.ContextResult leadCtx = SalesPilotAIContextService.buildContext('LEAD_CONTEXT', ld.Id);
            SalesPilotAIContextService.ContextResult oppCtx = SalesPilotAIContextService.buildContext('OPPORTUNITY_CONTEXT', opp.Id);
            SalesPilotAIContextService.ContextResult fuCtx = SalesPilotAIContextService.buildContext('FOLLOWUP_CONTEXT', null);
            SalesPilotAIContextService.ContextResult anaCtx = SalesPilotAIContextService.buildContext('SALES_ANALYTICS_CONTEXT', null);
            SalesPilotAIContextService.ContextResult genCtx = SalesPilotAIContextService.buildContext('GENERAL_SALES_CONTEXT', null);
            String grounded = SalesPilotAIContextService.buildGroundedPrompt('What should we do next?', leadCtx);
            Test.stopTest();

            // Lead PII checks
            System.assertEquals(true, leadCtx.hasData);
            System.assert(!leadCtx.contextText.contains('SecretFirst'));
            System.assert(!leadCtx.contextText.contains('SecretLast'));
            System.assert(!leadCtx.contextText.contains('SecretCorpXYZ'));
            System.assert(!leadCtx.contextText.contains('secret.pii@example.com'));
            System.assert(!leadCtx.contextText.contains('5559998888'));
            System.assert(leadCtx.contextText.contains('Score: 87/100'), '1 real interaction awards 7 engagement pts (30+30+20+7=87)');

            // Opportunity PII checks
            System.assertEquals(true, oppCtx.hasData);
            System.assert(!oppCtx.contextText.contains('SecretDealName99'));
            System.assert(oppCtx.contextText.contains('50000'));

            // Follow-up & Analytics checks
            System.assertEquals(true, fuCtx.hasData);
            System.assert(!fuCtx.contextText.contains('SecretCorpXYZ'));
            System.assertEquals(true, anaCtx.hasData);
            System.assertEquals(false, genCtx.hasData);

            // Grounding rules present
            System.assert(grounded.contains('Database Facts from AI Recommendations'));
            System.assert(grounded.contains('human approval'));
            System.assertEquals(false, SalesPilotAIController.isAIEnabled(), 'AI must remain disabled by default');
        }
    }

    @IsTest
    static void testInvalidIdsEmptyTypeAndUnauthorizedAccess() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'ctxneg');
        Lead ld;
        System.runAs(admin) {
            ld = new Lead(LastName = 'TypeCheck', Company = 'TypeCo');
            insert ld;

            Boolean threw = false;
            try { SalesPilotAIContextService.buildContext('LEAD_CONTEXT', null); } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw);

            threw = false;
            try { SalesPilotAIContextService.buildContext('OPPORTUNITY_CONTEXT', ld.Id); } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw, 'Passing Lead ID for Opportunity context must throw');

            threw = false;
            try { SalesPilotAIContextService.buildContext('UNKNOWN_CATEGORY', null); } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw);

            threw = false;
            try { SalesPilotAIContextService.buildGroundedPrompt('   ', null); } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw);
        }

        User restricted = createUser('Minimum Access - Salesforce', null, 'ctxnoac');
        System.runAs(restricted) {
            Boolean blocked = false;
            Test.startTest();
            try {
                SalesPilotAIContextService.buildContext('LEAD_CONTEXT', ld.Id);
            } catch (AuraHandledException e) {
                blocked = true;
            }
            Test.stopTest();
            System.assertEquals(true, blocked, 'Unauthorized user must be blocked by USER_MODE');
        }
    }
}
