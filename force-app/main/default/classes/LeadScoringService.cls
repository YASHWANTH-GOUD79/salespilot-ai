/**
 * @description Deterministic, configurable 0-100 Lead Scoring Engine for SalesPilot AI.
 *              Reads active rules from Lead_Scoring_Rule__mdt (cached via getAll()),
 *              evaluates one matching rule per category sorted by Sort_Order__c ASC
 *              and DeveloperName ASC, caps each category at Max_Category_Points__c,
 *              and clamps the final score to [0, 100].
 *
 *              External AI is never required for lead scoring.
 */
public with sharing class LeadScoringService {

    public static final String CAT_BUDGET = 'Budget Fit';
    public static final String CAT_INTEREST = 'Customer Interest';
    public static final String CAT_TIMELINE = 'Purchase Timeline';
    public static final String CAT_ENGAGEMENT = 'Engagement';

    public static final String CLASS_HOT = 'Hot';
    public static final String CLASS_WARM = 'Warm';
    public static final String CLASS_COLD = 'Cold';
    public static final String CLASS_UNSCORED = 'Unscored';

    private static final List<String> ORDERED_CATEGORIES = new List<String>{
        CAT_BUDGET, CAT_INTEREST, CAT_TIMELINE, CAT_ENGAGEMENT
    };

    private static final Integer MAX_EXPLANATION_LEN = 1000;
    private static final Integer MAX_RECOMMENDATION_LEN = 255;

    /**
     * @description Optional test seam allowing unit tests to inject empty, inactive,
     *              or custom rule sets without DML on Custom Metadata Types.
     */
    @TestVisible
    private static List<Lead_Scoring_Rule__mdt> testRulesOverride;

    /**
     * @description Sortable wrapper enforcing deterministic evaluation order:
     *              Sort_Order__c ASC, tie-break DeveloperName ASC.
     */
    private class RuleComparator implements Comparable {
        public Lead_Scoring_Rule__mdt rule;

        public RuleComparator(Lead_Scoring_Rule__mdt rule) {
            this.rule = rule;
        }

        public Integer compareTo(Object otherObj) {
            RuleComparator other = (RuleComparator) otherObj;
            Decimal a = this.rule.Sort_Order__c == null ? 999999 : this.rule.Sort_Order__c;
            Decimal b = other.rule.Sort_Order__c == null ? 999999 : other.rule.Sort_Order__c;
            if (a < b) {
                return -1;
            }
            if (a > b) {
                return 1;
            }
            String nameA = this.rule.DeveloperName == null ? '' : this.rule.DeveloperName;
            String nameB = other.rule.DeveloperName == null ? '' : other.rule.DeveloperName;
            return nameA.compareTo(nameB);
        }
    }

    /**
     * @description Structured explainable breakdown returned for UI or testing.
     */
    public class ScoreResult {
        public Integer totalScore;
        public String classification;
        public String explanation;
        public String recommendation;
        public Map<String, Integer> categoryScores;

        public ScoreResult() {
            this.totalScore = 0;
            this.classification = CLASS_UNSCORED;
            this.explanation = '';
            this.recommendation = '';
            this.categoryScores = new Map<String, Integer>();
        }
    }

    /**
     * @description Scores Leads in memory (ideal for before-insert/before-update triggers).
     *              Performs zero SOQL queries and zero DML.
     * @param leads List of Lead records to populate scoring fields on.
     * @return List of ScoreResult aligned by index with the input list.
     */
    public static List<ScoreResult> scoreLeadsInMemory(List<Lead> leads) {
        List<ScoreResult> results = new List<ScoreResult>();
        if (leads == null || leads.isEmpty()) {
            return results;
        }

        Map<String, List<Lead_Scoring_Rule__mdt>> rulesByCategory = loadActiveRulesByCategory();
        Datetime scoredAt = Datetime.now();

        for (Lead ld : leads) {
            ScoreResult res = evaluateLead(ld, rulesByCategory);
            ld.Lead_Score__c = res.totalScore;
            ld.Lead_Classification__c = res.classification;
            ld.Score_Explanation__c = truncate(res.explanation, MAX_EXPLANATION_LEN);
            ld.Priority_Recommendation__c = truncate(res.recommendation, MAX_RECOMMENDATION_LEN);
            ld.Last_Scored_Date__c = scoredAt;
            results.add(res);
        }

        return results;
    }

    /**
     * @description Creates Lead_Insight__c score snapshot records for a list of Leads.
     *              Bulk-safe single DML insert using USER_MODE.
     * @param leads List of already-scored Lead records with Ids.
     */
    public static void createScoreSnapshots(List<Lead> leads) {
        if (leads == null || leads.isEmpty()) {
            return;
        }

        List<Lead_Insight__c> snapshots = new List<Lead_Insight__c>();
        for (Lead ld : leads) {
            if (ld.Id == null) {
                continue;
            }
            snapshots.add(new Lead_Insight__c(
                Lead__c = ld.Id,
                Insight_Type__c = 'Score Snapshot',
                Source__c = 'Rule Engine',
                Score_Snapshot__c = ld.Lead_Score__c == null ? 0 : ld.Lead_Score__c,
                Summary__c = truncate(
                    'Classification: ' + (ld.Lead_Classification__c == null ? CLASS_UNSCORED : ld.Lead_Classification__c) +
                    ' | Score: ' + (ld.Lead_Score__c == null ? 0 : ld.Lead_Score__c.intValue()) + '/100' +
                    (String.isBlank(ld.Score_Explanation__c) ? '' : '\n' + ld.Score_Explanation__c),
                    2000
                ),
                Recommended_Action__c = truncate(ld.Priority_Recommendation__c, 1000),
                Approval_Status__c = 'Not Required'
            ));
        }

        if (!snapshots.isEmpty()) {
            Database.insert(snapshots, false, AccessLevel.USER_MODE);
        }
    }

    /**
     * @description Queries, rescores, updates Leads, and records Lead_Insight__c snapshots.
     * @param leadIds Set of Lead Ids to recalculate.
     * @return Updated List<Lead>.
     */
    public static List<Lead> recalculateAndSave(Set<Id> leadIds) {
        if (leadIds == null || leadIds.isEmpty()) {
            return new List<Lead>();
        }

        List<Lead> leads = [
            SELECT Id, Budget_Fit__c, Customer_Interest__c, Purchase_Timeline__c,
                   Engagement_Count__c, Lead_Score__c, Lead_Classification__c,
                   Score_Explanation__c, Priority_Recommendation__c, Last_Scored_Date__c
            FROM Lead
            WHERE Id IN :leadIds
            WITH USER_MODE
        ];

        if (leads.isEmpty()) {
            return leads;
        }

        scoreLeadsInMemory(leads);
        Database.update(leads, AccessLevel.USER_MODE);
        return leads;
    }

    /**
     * @description Evaluates a single Lead against grouped, pre-sorted rules.
     */
    @TestVisible
    private static ScoreResult evaluateLead(
        Lead ld,
        Map<String, List<Lead_Scoring_Rule__mdt>> rulesByCategory
    ) {
        ScoreResult res = new ScoreResult();

        if (ld == null || isUnscoredInput(ld)) {
            res.totalScore = 0;
            res.classification = CLASS_UNSCORED;
            res.explanation = 'Insufficient scoring inputs (Budget Fit, Customer Interest, Purchase Timeline, and Engagement are empty or unknown).';
            res.recommendation = 'Capture qualification details (budget, interest, timeline) to generate a lead score.';
            for (String cat : ORDERED_CATEGORIES) {
                res.categoryScores.put(cat, 0);
            }
            return res;
        }

        Integer runningTotal = 0;
        List<String> lines = new List<String>();

        for (String cat : ORDERED_CATEGORIES) {
            List<Lead_Scoring_Rule__mdt> catRules = rulesByCategory.get(cat);
            String inputVal = getInputValue(ld, cat);
            Integer engCount = getEngagementCount(ld);

            Integer awarded = 0;
            Integer cap = 0;
            String matchedRuleNote = 'no matching rule';

            if (catRules != null && !catRules.isEmpty()) {
                for (Lead_Scoring_Rule__mdt r : catRules) {
                    if (isMatch(cat, r.Field_Value__c, inputVal, engCount)) {
                        Integer rawPts = r.Points__c == null ? 0 : Math.max(0, r.Points__c.intValue());
                        cap = r.Max_Category_Points__c == null ? rawPts : Math.max(0, r.Max_Category_Points__c.intValue());
                        awarded = Math.min(rawPts, cap);
                        matchedRuleNote = r.Field_Value__c;
                        break; // First match only per category
                    }
                }
            } else {
                matchedRuleNote = 'no active metadata rules';
            }

            res.categoryScores.put(cat, awarded);
            runningTotal += awarded;

            String displayInput = (cat == CAT_ENGAGEMENT)
                ? String.valueOf(engCount) + ' interactions'
                : (String.isBlank(inputVal) ? 'Blank' : inputVal);
            lines.add(cat + ': ' + awarded + (cap > 0 ? '/' + cap : '') + ' pts (' + displayInput + ' [' + matchedRuleNote + '])');
        }

        res.totalScore = Math.min(100, Math.max(0, runningTotal));
        res.classification = classifyScore(res.totalScore);
        res.explanation = 'Total: ' + res.totalScore + '/100 | ' + String.join(lines, '; ');
        res.recommendation = buildRecommendation(res.classification);
        return res;
    }

    /**
     * @description Loads active scoring rules grouped by Category__c and sorted by
     *              Sort_Order__c ASC, tie-break DeveloperName ASC.
     */
    @TestVisible
    private static Map<String, List<Lead_Scoring_Rule__mdt>> loadActiveRulesByCategory() {
        List<Lead_Scoring_Rule__mdt> source = (testRulesOverride != null)
            ? testRulesOverride
            : Lead_Scoring_Rule__mdt.getAll().values();

        Map<String, List<RuleComparator>> sortable = new Map<String, List<RuleComparator>>();
        for (Lead_Scoring_Rule__mdt r : source) {
            if (r == null || r.Is_Active__c != true || String.isBlank(r.Category__c)) {
                continue;
            }
            if (!sortable.containsKey(r.Category__c)) {
                sortable.put(r.Category__c, new List<RuleComparator>());
            }
            sortable.get(r.Category__c).add(new RuleComparator(r));
        }

        Map<String, List<Lead_Scoring_Rule__mdt>> grouped = new Map<String, List<Lead_Scoring_Rule__mdt>>();
        for (String cat : sortable.keySet()) {
            List<RuleComparator> comps = sortable.get(cat);
            comps.sort();
            List<Lead_Scoring_Rule__mdt> ordered = new List<Lead_Scoring_Rule__mdt>();
            for (RuleComparator c : comps) {
                ordered.add(c.rule);
            }
            grouped.put(cat, ordered);
        }
        return grouped;
    }

    private static Boolean isUnscoredInput(Lead ld) {
        Boolean budgetBlank = String.isBlank(ld.Budget_Fit__c) || ld.Budget_Fit__c.equalsIgnoreCase('Unknown');
        Boolean interestBlank = String.isBlank(ld.Customer_Interest__c) || ld.Customer_Interest__c.equalsIgnoreCase('None');
        Boolean timelineBlank = String.isBlank(ld.Purchase_Timeline__c) || ld.Purchase_Timeline__c.equalsIgnoreCase('Unknown');
        Boolean noEngagement = getEngagementCount(ld) <= 0;
        return budgetBlank && interestBlank && timelineBlank && noEngagement;
    }

    private static String getInputValue(Lead ld, String category) {
        if (category == CAT_BUDGET) {
            return ld.Budget_Fit__c;
        }
        if (category == CAT_INTEREST) {
            return ld.Customer_Interest__c;
        }
        if (category == CAT_TIMELINE) {
            return ld.Purchase_Timeline__c;
        }
        return null;
    }

    private static Integer getEngagementCount(Lead ld) {
        if (ld.Engagement_Count__c == null || ld.Engagement_Count__c < 0) {
            return 0;
        }
        return ld.Engagement_Count__c.intValue();
    }

    private static Boolean isMatch(String category, String ruleValue, String inputVal, Integer engCount) {
        if (String.isBlank(ruleValue)) {
            return false;
        }
        String trimmedRule = ruleValue.trim();

        if (category == CAT_ENGAGEMENT) {
            if (engCount <= 0) {
                return false;
            }
            if (trimmedRule.startsWith('>=')) {
                Integer threshold = parseIntegerSafe(trimmedRule.substring(2).trim());
                return threshold != null && engCount >= threshold;
            }
            if (trimmedRule.startsWith('>')) {
                Integer threshold = parseIntegerSafe(trimmedRule.substring(1).trim());
                return threshold != null && engCount > threshold;
            }
            Integer exact = parseIntegerSafe(trimmedRule);
            return exact != null && engCount == exact;
        }

        if (String.isBlank(inputVal) || inputVal.equalsIgnoreCase('Unknown') || inputVal.equalsIgnoreCase('None')) {
            return false;
        }
        return inputVal.trim().equalsIgnoreCase(trimmedRule);
    }

    private static Integer parseIntegerSafe(String s) {
        try {
            return Integer.valueOf(s);
        } catch (Exception e) {
            return null;
        }
    }

    public static String classifyScore(Integer score) {
        if (score == null) {
            return CLASS_UNSCORED;
        }
        if (score >= 75) {
            return CLASS_HOT;
        }
        if (score >= 45) {
            return CLASS_WARM;
        }
        return CLASS_COLD;
    }

    private static String buildRecommendation(String classification) {
        if (classification == CLASS_HOT) {
            return 'High priority: contact within 4 hours and schedule a discovery or demo call.';
        }
        if (classification == CLASS_WARM) {
            return 'Medium priority: follow up within 24 hours with tailored value content.';
        }
        if (classification == CLASS_COLD) {
            return 'Low priority: enroll in periodic nurture follow-ups and qualify further.';
        }
        return 'Capture qualification details (budget, interest, timeline) to generate a lead score.';
    }

    private static String truncate(String val, Integer maxLen) {
        if (val == null || val.length() <= maxLen) {
            return val;
        }
        return val.substring(0, maxLen);
    }
}
