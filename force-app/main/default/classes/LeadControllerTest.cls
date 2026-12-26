@IsTest
private class LeadControllerTest {

    private static User createUser(String profileName, String permSetName, String aliasPrefix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String key = aliasPrefix + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'Ctrl', LastName = 'User', Email = key, Username = key,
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
    static void testCrudScoringDuplicatesAndApproval() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'ctrladm');
        System.runAs(admin) {
            Lead input = new Lead(
                FirstName = 'Jane', LastName = 'Doe', Company = 'Acme AI',
                Email = 'jane@acmeai.com', Budget_Fit__c = 'High',
                Customer_Interest__c = 'High', Purchase_Timeline__c = 'Immediate',
                Engagement_Count__c = 5, Region__c = 'North'
            );

            Test.startTest();
            Lead created = LeadController.createLead(input);
            System.assertNotEquals(null, created.Id);
            System.assertEquals(100, created.Lead_Score__c.intValue());
            System.assertEquals('Hot', created.Lead_Classification__c);

            LeadController.LeadPageResult page = LeadController.getLeads('Acme AI', null, 'Hot', false, 10, 1);
            System.assertEquals(1, page.totalCount);
            System.assertEquals(1, page.records.size());

            LeadController.LeadDetailResult detail = LeadController.getLeadDetail(created.Id);
            System.assertEquals(created.Id, detail.leadRecord.Id);
            System.assertEquals(1, detail.insights.size(), 'Score Snapshot insight should be created');

            // Update lead input & confirm automatic re-scoring via LeadScoringService
            Lead patch = new Lead(Id = created.Id, Budget_Fit__c = 'Low', Customer_Interest__c = 'Low', Purchase_Timeline__c = '6+ Months', Engagement_Count__c = 0);
            Lead updated = LeadController.updateLead(patch);
            System.assertEquals(15, updated.Lead_Score__c.intValue());
            System.assertEquals('Cold', updated.Lead_Classification__c);

            Lead rescored = LeadController.recalculateLeadScore(created.Id);
            System.assertEquals(15, rescored.Lead_Score__c.intValue());

            List<LeadDuplicateService.DuplicateMatch> dups = LeadController.checkLeadDuplicates(new List<Id>{ created.Id });
            System.assertEquals(0, dups.size());

            List<LeadAssignmentService.AssignmentResult> assigns = LeadController.assignLeads(new List<Id>{ created.Id });
            System.assertEquals(1, assigns.size());
            System.assertEquals(false, assigns[0].assigned);

            Lead_Insight__c approved = LeadController.updateInsightApproval(detail.insights[0].Id, 'Approved');
            System.assertEquals('Approved', approved.Approval_Status__c);
            System.assertEquals(admin.Id, approved.Approved_By__c);
            Test.stopTest();
        }
    }

    @IsTest
    static void testValidationAndNegativeCases() {
        User admin = createUser('System Administrator', 'SalesPilot_Admin', 'ctrlneg');
        System.runAs(admin) {
            Test.startTest();
            assertAuraError('createLead null', 'CREATE_NULL');
            assertAuraError('getLeadDetail null', 'DETAIL_NULL');
            assertAuraError('updateLead null', 'UPDATE_NULL');
            assertAuraError('recalculate null', 'RESCORE_NULL');
            assertAuraError('dups empty', 'DUPS_EMPTY');
            assertAuraError('assign empty', 'ASSIGN_EMPTY');
            assertAuraError('approval invalid', 'APPROVAL_INVALID');
            Test.stopTest();
        }
    }

    private static void assertAuraError(String label, String scenario) {
        Boolean threw = false;
        try {
            if (scenario == 'CREATE_NULL') { LeadController.createLead(null); }
            else if (scenario == 'DETAIL_NULL') { LeadController.getLeadDetail(null); }
            else if (scenario == 'UPDATE_NULL') { LeadController.updateLead(null); }
            else if (scenario == 'RESCORE_NULL') { LeadController.recalculateLeadScore(null); }
            else if (scenario == 'DUPS_EMPTY') { LeadController.checkLeadDuplicates(new List<Id>()); }
            else if (scenario == 'ASSIGN_EMPTY') { LeadController.assignLeads(new List<Id>()); }
            else if (scenario == 'APPROVAL_INVALID') { LeadController.updateInsightApproval(null, 'Maybe'); }
        } catch (AuraHandledException e) {
            threw = true;
            System.assert(!e.getMessage().contains('StackTrace'), 'Must never expose stack trace');
        }
        System.assertEquals(true, threw, label + ' must throw controlled AuraHandledException');
    }

    @IsTest
    static void testUnauthorizedUserBlockedByUserMode() {
        User restricted = createUser('Minimum Access - Salesforce', null, 'norep');
        System.runAs(restricted) {
            Boolean blocked = false;
            Test.startTest();
            try {
                LeadController.getLeads(null, null, null, false, 10, 1);
            } catch (AuraHandledException e) {
                blocked = true;
            }
            Test.stopTest();
            System.assertEquals(true, blocked, 'User without Lead access must be blocked cleanly');
        }
    }
}
