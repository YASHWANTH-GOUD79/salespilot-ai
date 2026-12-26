@IsTest
private class LeadScoringServiceTest {

    private static Lead buildLead(
        String lastName,
        String company,
        String budget,
        String interest,
        String timeline,
        Integer engagement
    ) {
        return new Lead(
            LastName = lastName,
            Company = company,
            Budget_Fit__c = budget,
            Customer_Interest__c = interest,
            Purchase_Timeline__c = timeline,
            Engagement_Count__c = engagement
        );
    }

    @IsTest
    static void testMaxScoreHotLead() {
        Lead ld = buildLead('Hot Prospect', 'Acme Corp', 'High', 'High', 'Immediate', 6);

        Test.startTest();
        List<LeadScoringService.ScoreResult> results = LeadScoringService.scoreLeadsInMemory(new List<Lead>{ ld });
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Should return one result');
        System.assertEquals(100, ld.Lead_Score__c.intValue(), 'Theoretical maximum score must be exactly 100');
        System.assertEquals('Hot', ld.Lead_Classification__c, 'Score 100 must be classified Hot');
        System.assertEquals(30, results[0].categoryScores.get('Budget Fit'));
        System.assertEquals(30, results[0].categoryScores.get('Customer Interest'));
        System.assertEquals(20, results[0].categoryScores.get('Purchase Timeline'));
        System.assertEquals(20, results[0].categoryScores.get('Engagement'));
        System.assert(ld.Score_Explanation__c.contains('100/100'), 'Explanation must include total score');
        System.assertNotEquals(null, ld.Last_Scored_Date__c, 'Last_Scored_Date__c must be stamped');
    }

    @IsTest
    static void testEngagementHighestFirstNoDoubleCounting() {
        Lead highEng = buildLead('HighEng', 'Beta Inc', 'Unknown', 'None', 'Unknown', 10);
        Lead midEng  = buildLead('MidEng',  'Beta Inc', 'Unknown', 'None', 'Unknown', 4);
        Lead lowEng  = buildLead('LowEng',  'Beta Inc', 'Unknown', 'None', 'Unknown', 1);

        Test.startTest();
        LeadScoringService.scoreLeadsInMemory(new List<Lead>{ highEng, midEng, lowEng });
        Test.stopTest();

        System.assertEquals(20, highEng.Lead_Score__c.intValue(), '10 interactions must award 20 pts only (not 20+14+7)');
        System.assertEquals(14, midEng.Lead_Score__c.intValue(), '4 interactions must award 14 pts only');
        System.assertEquals(7,  lowEng.Lead_Score__c.intValue(), '1 interaction must award 7 pts only');
    }

    @IsTest
    static void testWarmAndColdBoundaries() {
        // Warm: Budget Medium (18) + Interest Medium (18) + Timeline 3-6 Months (8) + Eng 1 (7) = 51
        Lead warmLead = buildLead('Warm', 'Gamma LLC', 'Medium', 'Medium', '3-6 Months', 1);
        // Cold: Budget Low (6) + Interest Low (6) + Timeline 6+ Months (3) + Eng 0 (0) = 15
        Lead coldLead = buildLead('Cold', 'Delta LLC', 'Low', 'Low', '6+ Months', 0);
        // Boundary 75: Budget High (30) + Interest High (30) + Timeline 3-6 Months (8) + Eng 1 (7) = 75 -> Hot
        Lead boundaryHot = buildLead('BoundaryHot', 'Edge Inc', 'High', 'High', '3-6 Months', 1);

        Test.startTest();
        LeadScoringService.scoreLeadsInMemory(new List<Lead>{ warmLead, coldLead, boundaryHot });
        Test.stopTest();

        System.assertEquals(51, warmLead.Lead_Score__c.intValue());
        System.assertEquals('Warm', warmLead.Lead_Classification__c);
        System.assertEquals(15, coldLead.Lead_Score__c.intValue());
        System.assertEquals('Cold', coldLead.Lead_Classification__c);
        System.assertEquals(75, boundaryHot.Lead_Score__c.intValue());
        System.assertEquals('Hot', boundaryHot.Lead_Classification__c);
    }

    @IsTest
    static void testUnscoredEmptyAndUnknownInputs() {
        Lead blankLead = new Lead(LastName = 'Blank', Company = 'Empty Co');
        Lead unknownLead = buildLead('Unknown', 'Unknown Co', 'Unknown', 'None', 'Unknown', 0);

        Test.startTest();
        LeadScoringService.scoreLeadsInMemory(new List<Lead>{ blankLead, unknownLead });
        Test.stopTest();

        System.assertEquals(0, blankLead.Lead_Score__c.intValue());
        System.assertEquals('Unscored', blankLead.Lead_Classification__c);
        System.assertEquals(0, unknownLead.Lead_Score__c.intValue());
        System.assertEquals('Unscored', unknownLead.Lead_Classification__c);
    }

    @IsTest
    static void testEmptyAndInactiveMetadataHandledSafely() {
        LeadScoringService.testRulesOverride = new List<Lead_Scoring_Rule__mdt>{
            new Lead_Scoring_Rule__mdt(
                DeveloperName = 'Inactive_Rule',
                Category__c = 'Budget Fit',
                Field_Value__c = 'High',
                Points__c = 30,
                Max_Category_Points__c = 30,
                Sort_Order__c = 1,
                Is_Active__c = false
            )
        };
        Lead ld = buildLead('NoRules', 'Safe Corp', 'High', 'High', 'Immediate', 5);

        Test.startTest();
        LeadScoringService.scoreLeadsInMemory(new List<Lead>{ ld });
        Test.stopTest();

        LeadScoringService.testRulesOverride = null;

        System.assertEquals(0, ld.Lead_Score__c.intValue(), 'Inactive rules must award 0 points safely');
        System.assertEquals('Cold', ld.Lead_Classification__c);
        System.assert(ld.Score_Explanation__c.contains('no active metadata rules'));
    }

    @IsTest
    static void testTieBreakAndCategoryCapEnforcement() {
        // Two rules with identical Sort_Order__c: DeveloperName ASC ('A_Rule' wins over 'B_Rule')
        // Also tests clamping when Points__c exceeds Max_Category_Points__c
        LeadScoringService.testRulesOverride = new List<Lead_Scoring_Rule__mdt>{
            new Lead_Scoring_Rule__mdt(
                DeveloperName = 'B_Rule',
                Category__c = 'Budget Fit',
                Field_Value__c = 'High',
                Points__c = 10,
                Max_Category_Points__c = 30,
                Sort_Order__c = 5,
                Is_Active__c = true
            ),
            new Lead_Scoring_Rule__mdt(
                DeveloperName = 'A_Rule',
                Category__c = 'Budget Fit',
                Field_Value__c = 'High',
                Points__c = 50,
                Max_Category_Points__c = 30,
                Sort_Order__c = 5,
                Is_Active__c = true
            )
        };
        Lead ld = buildLead('TieBreak', 'Cap Corp', 'High', 'None', 'Unknown', 0);

        Test.startTest();
        LeadScoringService.scoreLeadsInMemory(new List<Lead>{ ld });
        Test.stopTest();

        LeadScoringService.testRulesOverride = null;

        System.assertEquals(30, ld.Lead_Score__c.intValue(), 'Tie-break A_Rule wins and caps at Max_Category_Points__c (30)');
    }

    @IsTest
    static void testBulk200LeadsAndRecalculateAndSave() {
        User adminUser = createTestUserWithPermSet('SalesPilot_Admin', 'spadmin');

        System.runAs(adminUser) {
            List<Lead> bulkLeads = new List<Lead>();
            for (Integer i = 0; i < 200; i++) {
                bulkLeads.add(buildLead('BulkLead' + i, 'BulkCo ' + i, 'High', 'Medium', '1-3 Months', 3));
            }
            insert bulkLeads;

            Set<Id> leadIds = new Map<Id, Lead>(bulkLeads).keySet();

            Test.startTest();
            List<Lead> updated = LeadScoringService.recalculateAndSave(leadIds);
            Test.stopTest();

            // Budget High (30) + Interest Medium (18) + Timeline 1-3M (14) + Engagement >=3 (14) = 76 -> Hot
            System.assertEquals(200, updated.size(), 'All 200 leads must be processed');
            for (Lead ld : updated) {
                System.assertEquals(76, ld.Lead_Score__c.intValue());
                System.assertEquals('Hot', ld.Lead_Classification__c);
            }

            Integer snapshotCount = [SELECT COUNT() FROM Lead_Insight__c WHERE Lead__c IN :leadIds AND Insight_Type__c = 'Score Snapshot'];
            System.assertEquals(200, snapshotCount, '200 Score Snapshot insights should be created');
        }
    }

    private static User createTestUserWithPermSet(String permSetName, String aliasPrefix) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        String uniqueKey = aliasPrefix + String.valueOf(Datetime.now().getTime()) + '@salespilot.test';
        User u = new User(
            FirstName = 'Test',
            LastName = 'Admin',
            Email = uniqueKey,
            Username = uniqueKey,
            Alias = aliasPrefix.left(8),
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        insert u;

        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = :permSetName LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }

    @IsTest
    static void testNullAndEmptyInputGuards() {
        Test.startTest();
        System.assertEquals(0, LeadScoringService.scoreLeadsInMemory(null).size());
        System.assertEquals(0, LeadScoringService.scoreLeadsInMemory(new List<Lead>()).size());
        System.assertEquals(0, LeadScoringService.recalculateAndSave(null).size());
        System.assertEquals(0, LeadScoringService.recalculateAndSave(new Set<Id>()).size());
        LeadScoringService.createScoreSnapshots(null);
        System.assertEquals('Unscored', LeadScoringService.classifyScore(null));
        Test.stopTest();
    }
}
