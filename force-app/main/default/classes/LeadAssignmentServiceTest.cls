@IsTest
private class LeadAssignmentServiceTest {

    private static User createUser(String permSetName, String aliasPrefix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        String key = aliasPrefix + String.valueOf(Datetime.now().getTime()) + Math.abs(Crypto.getRandomInteger()) + '@salespilot.test';
        User u = new User(
            FirstName = 'Test', LastName = 'User', Email = key, Username = key,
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
    static void testInactiveOrgTemplatePreservesOwner() {
        User admin = createUser('SalesPilot_Admin', 'asgnadm');
        System.runAs(admin) {
            Lead ld = new Lead(
                LastName = 'TemplateTest', Company = 'TestCo',
                Region__c = 'Global', Lead_Score__c = 90
            );
            insert ld;

            Test.startTest();
            List<LeadAssignmentService.AssignmentResult> results = LeadAssignmentService.assignAndSave(new Set<Id>{ ld.Id });
            Test.stopTest();

            LeadAssignmentService.AssignmentResult r = results[0];
            System.assertEquals(false, r.assigned, 'Inactive Hot_Lead_Template must not reassign lead');
            System.assertEquals(admin.Id, r.newOwnerId, 'Existing owner must be preserved');
            System.assert(r.reason.contains('No active assignment rules'), 'Should report missing active rules');
        }
    }

    @IsTest
    static void testPriorityMatchingAndMissingTargetPreservesOwner() {
        User admin = createUser('SalesPilot_Admin', 'asgn1');
        User targetUser = createUser(null, 'tgtrp');

        System.runAs(admin) {
            LeadAssignmentService.testRulesOverride = new List<Lead_Assignment_Rule__mdt>{
                new Lead_Assignment_Rule__mdt(
                    DeveloperName = 'Invalid_Queue_Rule',
                    Priority__c = 5,
                    Region__c = 'East',
                    Target_Type__c = 'Queue',
                    Target_Developer_Name__c = 'NonExistent_Queue_XYZ',
                    Is_Active__c = true
                ),
                new Lead_Assignment_Rule__mdt(
                    DeveloperName = 'North_User_Rule',
                    Priority__c = 10,
                    Region__c = 'North',
                    Min_Score__c = 70,
                    Target_Type__c = 'User',
                    Target_Developer_Name__c = targetUser.Username,
                    Is_Active__c = true
                )
            };

            Lead eastLead = new Lead(
                LastName = 'East', Company = 'ECo', Region__c = 'East',
                Budget_Fit__c = 'High', Customer_Interest__c = 'High',
                Purchase_Timeline__c = 'Immediate', Engagement_Count__c = 5, OwnerId = admin.Id
            );
            Lead northLead = new Lead(
                LastName = 'North', Company = 'NCo', Region__c = 'North',
                Budget_Fit__c = 'High', Customer_Interest__c = 'High',
                Purchase_Timeline__c = 'Immediate', Engagement_Count__c = 5, OwnerId = admin.Id
            );
            Lead coldNorth = new Lead(
                LastName = 'ColdN', Company = 'NCo2', Region__c = 'North',
                Budget_Fit__c = 'Low', Customer_Interest__c = 'Low',
                Purchase_Timeline__c = '6+ Months', Engagement_Count__c = 0, OwnerId = admin.Id
            );
            insert new List<Lead>{ eastLead, northLead, coldNorth };

            Test.startTest();
            List<LeadAssignmentService.AssignmentResult> results = LeadAssignmentService.assignAndSave(
                new Set<Id>{ eastLead.Id, northLead.Id, coldNorth.Id }
            );
            Test.stopTest();
            LeadAssignmentService.testRulesOverride = null;

            Map<Id, LeadAssignmentService.AssignmentResult> byId = new Map<Id, LeadAssignmentService.AssignmentResult>();
            for (LeadAssignmentService.AssignmentResult ar : results) {
                byId.put(ar.leadId, ar);
            }

            System.assertEquals(false, byId.get(eastLead.Id).assigned, 'Missing queue must preserve owner');
            System.assert(byId.get(eastLead.Id).reason.contains('not found'));
            // Re-run assignAndSave: LeadTrigger.before insert already assigned northLead to targetUser
            System.assertEquals(targetUser.Id, [SELECT OwnerId FROM Lead WHERE Id = :northLead.Id].OwnerId, 'LeadTrigger must auto-assign North hot lead');
            System.assertEquals(false, byId.get(northLead.Id).assigned, 'Already owned by matched target on second run');
            System.assert(byId.get(northLead.Id).reason.contains('already owned'));
            System.assertEquals(false, byId.get(coldNorth.Id).assigned, 'Below min score must not match');
        }
    }

    @IsTest
    static void testBulk200AndNullGuards() {
        User admin = createUser('SalesPilot_Admin', 'blkadm');
        User targetUser = createUser(null, 'blkrep');

        System.runAs(admin) {
            LeadAssignmentService.testRulesOverride = new List<Lead_Assignment_Rule__mdt>{
                new Lead_Assignment_Rule__mdt(
                    DeveloperName = 'Global_Rule',
                    Priority__c = 1,
                    Region__c = 'Global',
                    Target_Type__c = 'User',
                    Target_Developer_Name__c = targetUser.Username,
                    Is_Active__c = true
                )
            };

            List<Lead> leads = new List<Lead>();
            for (Integer i = 0; i < 200; i++) {
                leads.add(new Lead(LastName = 'Bulk' + i, Company = 'BCo' + i, Region__c = 'West', OwnerId = admin.Id));
            }
            insert leads;
            Set<Id> ids = new Map<Id, Lead>(leads).keySet();

            Test.startTest();
            List<LeadAssignmentService.AssignmentResult> results = LeadAssignmentService.assignAndSave(ids);
            System.assertEquals(0, LeadAssignmentService.evaluateAssignments(null).size());
            System.assertEquals(0, LeadAssignmentService.assignAndSave(new Set<Id>()).size());
            Test.stopTest();
            LeadAssignmentService.testRulesOverride = null;

            System.assertEquals(200, results.size());
            Integer reassigned = [SELECT COUNT() FROM Lead WHERE Id IN :ids AND OwnerId = :targetUser.Id];
            System.assertEquals(200, reassigned, 'All 200 leads should be assigned to target user');
        }
    }
}
