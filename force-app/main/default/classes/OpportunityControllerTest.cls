@IsTest
private class OpportunityControllerTest {

    private static User createUser(String profileName, String permSetName, String aliasPrefix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String key = aliasPrefix + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'Opp', LastName = 'User', Email = key, Username = key,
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
    static void testOpportunityCrudPipelineAndClosedLostValidation() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'oppcadm');
        System.runAs(admin) {
            Opportunity input = new Opportunity(
                Name = 'Enterprise Deal',
                StageName = 'Proposal/Price Quote',
                CloseDate = Date.today().addDays(15),
                Amount = 75000,
                Probability = 60,
                Last_Activity_Date__c = Date.today(),
                Originating_Lead_Score__c = 82
            );

            Test.startTest();
            Opportunity created = OpportunityController.createOpportunity(input);
            System.assertNotEquals(null, created.Id);
            System.assertEquals('Healthy', created.Deal_Health__c);

            List<Opportunity> listRes = OpportunityController.getOpportunities('Proposal/Price Quote', 'Healthy', true, 10);
            System.assertEquals(1, listRes.size());

            OpportunityController.OpportunityDetailResult detail = OpportunityController.getOpportunityDetail(created.Id);
            System.assertEquals(created.Id, detail.opportunityRecord.Id);

            List<OpportunityController.PipelineStageGroup> board = OpportunityController.getPipelineBoard();
            System.assertEquals(1, board.size());
            System.assertEquals(75000, board[0].totalAmount);

            // Attempt Closed Lost without Loss Reason -> must throw controlled error
            Boolean missingLossBlocked = false;
            try {
                OpportunityController.updateOpportunity(new Opportunity(Id = created.Id, StageName = 'Closed Lost'));
            } catch (AuraHandledException e) {
                missingLossBlocked = true;
            }
            System.assertEquals(true, missingLossBlocked, 'Closed Lost without Loss Reason must be rejected');

            // Close Lost WITH valid Loss Reason -> succeeds
            Opportunity closedLost = OpportunityController.updateOpportunity(
                new Opportunity(Id = created.Id, StageName = 'Closed Lost', Loss_Reason__c = 'Price')
            );
            System.assertEquals(0, closedLost.Deal_Health_Score__c.intValue());
            System.assertEquals('Critical', closedLost.Deal_Health__c);

            OpportunityHealthService.HealthResult recalc = OpportunityController.recalculateDealHealth(created.Id);
            System.assertEquals(true, recalc.isClosed);
            Test.stopTest();
        }
    }

    @IsTest
    static void testNegativeAndUnauthorizedAccess() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'oppneg');
        System.runAs(admin) {
            Boolean threw = false;
            try { OpportunityController.createOpportunity(null); } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw);

            threw = false;
            try { OpportunityController.createOpportunity(new Opportunity(Name = 'Bad Lost', StageName = 'Closed Lost', CloseDate = Date.today())); } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw);

            threw = false;
            try { OpportunityController.getOpportunityDetail(null); } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw);

            threw = false;
            try { OpportunityController.updateOpportunity(null); } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw);

            threw = false;
            try { OpportunityController.recalculateDealHealth(null); } catch (AuraHandledException e) { threw = true; }
            System.assertEquals(true, threw);
        }

        User restricted = createUser('Minimum Access - Salesforce', null, 'oppnoac');
        System.runAs(restricted) {
            Boolean blocked = false;
            Test.startTest();
            try {
                OpportunityController.getOpportunities(null, null, true, 10);
            } catch (AuraHandledException e) {
                blocked = true;
            }
            Test.stopTest();
            System.assertEquals(true, blocked, 'Unauthorized user must be blocked cleanly by USER_MODE');
        }
    }
}
