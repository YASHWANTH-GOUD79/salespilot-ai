/**
 * @description Deterministic Deal Health Calculation Service for Opportunity records.
 *              Uses only deployed standard & custom fields (no AI predictions).
 *
 *              Scoring rules:
 *              - Closed Won  : Score 100, Health = Healthy
 *              - Closed Lost : Score 0,   Health = Critical (recorded as closed loss, not active risk)
 *              - Open Deals  : Start at 100; deduct for overdue/missing close date, inactivity,
 *                              missing/zero amount, low probability, and low originating lead score;
 *                              +5 bonus for strong originating lead score (>= 75). Clamped [0, 100].
 *
 *              Thresholds for open deals:
 *              - 70-100 : Healthy
 *              - 40-69  : At Risk
 *              - 0-39   : Critical
 */
public with sharing class OpportunityHealthService {

    public static final String HEALTH_HEALTHY = 'Healthy';
    public static final String HEALTH_AT_RISK = 'At Risk';
    public static final String HEALTH_CRITICAL = 'Critical';

    public static final String STAGE_CLOSED_WON = 'Closed Won';
    public static final String STAGE_CLOSED_LOST = 'Closed Lost';

    private static final Integer MAX_RISK_LEN = 1000;

    public class HealthResult {
        @AuraEnabled public Id opportunityId;
        @AuraEnabled public Integer score;
        @AuraEnabled public String health;
        @AuraEnabled public String summary;
        @AuraEnabled public Boolean isClosed;

        public HealthResult(Id oppId, Integer score, String health, String summary, Boolean isClosed) {
            this.opportunityId = oppId;
            this.score = score;
            this.health = health;
            this.summary = summary;
            this.isClosed = isClosed;
        }
    }

    /**
     * @description Evaluates Opportunity health in memory (zero SOQL, zero DML).
     */
    public static List<HealthResult> evaluateInMemory(List<Opportunity> opportunities) {
        List<HealthResult> results = new List<HealthResult>();
        if (opportunities == null || opportunities.isEmpty()) {
            return results;
        }

        Date today = Date.today();
        for (Opportunity opp : opportunities) {
            if (opp == null) {
                continue;
            }
            HealthResult res = calculateSingle(opp, today);
            opp.Deal_Health_Score__c = res.score;
            opp.Deal_Health__c = res.health;
            opp.Risk_Summary__c = truncate(res.summary, MAX_RISK_LEN);
            results.add(res);
        }
        return results;
    }

    /**
     * @description Queries Opportunities by Id, recalculates deal health, and saves in USER_MODE.
     */
    public static List<HealthResult> recalculateAndSave(Set<Id> opportunityIds) {
        if (opportunityIds == null || opportunityIds.isEmpty()) {
            return new List<HealthResult>();
        }

        List<Opportunity> opps = [
            SELECT Id, Name, StageName, Probability, CloseDate, Amount,
                   Last_Activity_Date__c, Loss_Reason__c, Originating_Lead_Score__c,
                   Deal_Health__c, Deal_Health_Score__c, Risk_Summary__c, IsClosed, IsWon
            FROM Opportunity
            WHERE Id IN :opportunityIds
            WITH USER_MODE
        ];

        List<HealthResult> results = evaluateInMemory(opps);
        List<Opportunity> toUpdate = new List<Opportunity>();
        for (Opportunity opp : opps) {
            toUpdate.add(new Opportunity(
                Id = opp.Id,
                Deal_Health__c = opp.Deal_Health__c,
                Deal_Health_Score__c = opp.Deal_Health_Score__c,
                Risk_Summary__c = opp.Risk_Summary__c
            ));
        }
        if (!toUpdate.isEmpty()) {
            Database.update(toUpdate, AccessLevel.USER_MODE);
        }
        return results;
    }

    @TestVisible
    private static HealthResult calculateSingle(Opportunity opp, Date today) {
        String stage = opp.StageName == null ? '' : opp.StageName.trim();

        // Closed Won state
        if (stage.equalsIgnoreCase(STAGE_CLOSED_WON) || opp.IsWon == true) {
            return new HealthResult(
                opp.Id, 100, HEALTH_HEALTHY,
                'Closed Won - no active deal risk.',
                true
            );
        }

        // Closed Lost state
        if (stage.equalsIgnoreCase(STAGE_CLOSED_LOST) || opp.IsClosed == true) {
            String reason = String.isBlank(opp.Loss_Reason__c) ? 'Not specified' : opp.Loss_Reason__c;
            return new HealthResult(
                opp.Id, 0, HEALTH_CRITICAL,
                'Closed Lost (Loss Reason: ' + reason + '). Not an active pipeline risk.',
                true
            );
        }

        // Open Opportunity deterministic health calculation
        Integer score = 100;
        List<String> factors = new List<String>();

        // 1. Close Date evaluation
        if (opp.CloseDate == null) {
            score -= 15;
            factors.add('Missing Close Date (-15)');
        } else if (opp.CloseDate < today) {
            score -= 35;
            factors.add('Overdue Close Date (-35)');
        } else if (opp.CloseDate <= today.addDays(7) && (opp.Probability == null || opp.Probability < 50)) {
            score -= 15;
            factors.add('Closing within 7 days with low probability (-15)');
        }

        // 2. Activity recency evaluation
        if (opp.Last_Activity_Date__c == null) {
            score -= 10;
            factors.add('No recorded activity date (-10)');
        } else {
            Integer daysIdle = opp.Last_Activity_Date__c.daysBetween(today);
            if (daysIdle >= 30) {
                score -= 25;
                factors.add('Inactive for ' + daysIdle + ' days (-25)');
            } else if (daysIdle >= 14) {
                score -= 15;
                factors.add('Inactive for ' + daysIdle + ' days (-15)');
            }
        }

        // 3. Amount & probability completeness
        if (opp.Amount == null || opp.Amount <= 0) {
            score -= 10;
            factors.add('Missing or zero revenue amount (-10)');
        }
        if (opp.Probability != null && opp.Probability < 25) {
            score -= 15;
            factors.add('Low probability ' + opp.Probability.intValue() + '% (-15)');
        }

        // 4. Originating Lead score signal
        if (opp.Originating_Lead_Score__c != null) {
            if (opp.Originating_Lead_Score__c >= 75) {
                score += 5;
                factors.add('Strong originating Lead score (+5)');
            } else if (opp.Originating_Lead_Score__c < 45) {
                score -= 5;
                factors.add('Low originating Lead score (-5)');
            }
        }

        score = Math.min(100, Math.max(0, score));
        String health = classifyHealth(score);
        String summary = factors.isEmpty()
            ? 'Healthy (' + score + '/100): No active risk factors detected.'
            : health + ' (' + score + '/100): ' + String.join(factors, '; ');

        return new HealthResult(opp.Id, score, health, summary, false);
    }

    public static String classifyHealth(Integer score) {
        if (score == null) {
            return HEALTH_AT_RISK;
        }
        if (score >= 70) {
            return HEALTH_HEALTHY;
        }
        if (score >= 40) {
            return HEALTH_AT_RISK;
        }
        return HEALTH_CRITICAL;
    }

    private static String truncate(String val, Integer maxLen) {
        if (val == null || val.length() <= maxLen) {
            return val;
        }
        return val.substring(0, maxLen);
    }
}
