/**
 * @description Bulk-efficient, deterministic Sales Analytics & Forecasting Service for SalesPilot AI.
 *              Powers executive KPIs, Lead/Opportunity/Follow-Up breakdowns, and Sales Rep performance.
 *
 *              Key Metric Formulas:
 *              - Lead Conversion Rate  = Converted Leads / Total Leads in scope * 100
 *              - Weighted Pipeline     = SUM(Amount * Probability / 100) for Open Opportunities (IsClosed = false)
 *              - Opportunity Win Rate  = Closed Won Count / (Closed Won + Closed Lost) * 100
 *              - Follow-Up Completion  = Completed SalesPilot Tasks / (Open + Completed SalesPilot Tasks) * 100
 *
 *              Security: Enforces with sharing and WITH USER_MODE on all queries.
 *              Returns aggregated non-PII metrics only.
 *              Deterministic calculations only (no AI predictions).
 */
public with sharing class SalesAnalyticsService {

    public static final String RANGE_ALL = 'ALL';
    public static final String RANGE_TODAY = 'TODAY';
    public static final String RANGE_THIS_WEEK = 'THIS_WEEK';
    public static final String RANGE_THIS_MONTH = 'THIS_MONTH';
    public static final String RANGE_THIS_QUARTER = 'THIS_QUARTER';
    public static final String RANGE_THIS_YEAR = 'THIS_YEAR';
    public static final String RANGE_CUSTOM = 'CUSTOM';

    private static final Integer MAX_REPS = 100;

    public class DateWindow {
        public Date startDate;
        public Date endDate;
        public Datetime startDt;
        public Datetime endDt;
        public Boolean bounded;

        public DateWindow(Date startDate, Date endDate) {
            this.startDate = startDate;
            this.endDate = endDate;
            this.bounded = (startDate != null && endDate != null);
            if (this.bounded) {
                this.startDt = Datetime.newInstance(startDate, Time.newInstance(0, 0, 0, 0));
                this.endDt = Datetime.newInstance(endDate, Time.newInstance(23, 59, 59, 999));
            }
        }
    }

    public class LeadAnalytics {
        @AuraEnabled public Integer totalLeads = 0;
        @AuraEnabled public Integer newLeadsInRange = 0;
        @AuraEnabled public Integer convertedLeads = 0;
        @AuraEnabled public Integer hotLeads = 0;
        @AuraEnabled public Integer warmLeads = 0;
        @AuraEnabled public Integer coldLeads = 0;
        @AuraEnabled public Integer unscoredLeads = 0;
        @AuraEnabled public Integer escalatedLeads = 0;
        @AuraEnabled public Decimal conversionRate = 0;
        @AuraEnabled public Map<String, Integer> byStatus = new Map<String, Integer>();
        @AuraEnabled public Map<String, Integer> byClassification = new Map<String, Integer>();
        @AuraEnabled public Map<String, Integer> bySource = new Map<String, Integer>();
        @AuraEnabled public Map<String, Integer> byRegion = new Map<String, Integer>();
    }

    public class StageMetric {
        @AuraEnabled public String stageName;
        @AuraEnabled public Integer dealCount = 0;
        @AuraEnabled public Decimal totalAmount = 0;
        @AuraEnabled public Decimal weightedAmount = 0;
        public StageMetric(String stageName) {
            this.stageName = stageName;
        }
    }

    public class OpportunityAnalytics {
        @AuraEnabled public Integer openOpportunities = 0;
        @AuraEnabled public Integer overdueOpportunities = 0;
        @AuraEnabled public Integer wonCount = 0;
        @AuraEnabled public Integer lostCount = 0;
        @AuraEnabled public Decimal pipelineRevenue = 0;
        @AuraEnabled public Decimal weightedPipelineRevenue = 0;
        @AuraEnabled public Decimal closedWonRevenue = 0;
        @AuraEnabled public Decimal closedLostRevenue = 0;
        @AuraEnabled public Decimal averageOpportunityAmount = 0;
        @AuraEnabled public Decimal winRate = 0;
        @AuraEnabled public Map<String, Integer> byDealHealth = new Map<String, Integer>();
        @AuraEnabled public List<StageMetric> byStage = new List<StageMetric>();
    }

    public class FollowUpAnalytics {
        @AuraEnabled public Integer openTasks = 0;
        @AuraEnabled public Integer completedTasks = 0;
        @AuraEnabled public Integer overdueTasks = 0;
        @AuraEnabled public Integer escalatedLeads = 0;
        @AuraEnabled public Decimal completionRate = 0;
        @AuraEnabled public Map<String, Integer> byPriority = new Map<String, Integer>();
    }

    public class RepPerformance {
        @AuraEnabled public Id ownerId;
        @AuraEnabled public String repName;
        @AuraEnabled public Integer leadsOwned = 0;
        @AuraEnabled public Integer convertedLeads = 0;
        @AuraEnabled public Decimal conversionRate = 0;
        @AuraEnabled public Integer openOpportunities = 0;
        @AuraEnabled public Decimal pipelineAmount = 0;
        @AuraEnabled public Decimal wonRevenue = 0;
        @AuraEnabled public Integer completedFollowUps = 0;
        @AuraEnabled public Integer overdueFollowUps = 0;
        public RepPerformance(Id ownerId, String repName) {
            this.ownerId = ownerId;
            this.repName = repName;
        }
    }

    public class ExecutiveDashboard {
        @AuraEnabled public String rangePreset;
        @AuraEnabled public LeadAnalytics leads;
        @AuraEnabled public OpportunityAnalytics opportunities;
        @AuraEnabled public FollowUpAnalytics followUps;
        @AuraEnabled public List<RepPerformance> repPerformance;
    }

    @AuraEnabled(cacheable=true)
    public static ExecutiveDashboard getExecutiveDashboard(String rangePreset, Date customStart, Date customEnd) {
        try {
            DateWindow win = resolveDateWindow(rangePreset, customStart, customEnd);
            ExecutiveDashboard dash = new ExecutiveDashboard();
            dash.rangePreset = String.isBlank(rangePreset) ? RANGE_ALL : rangePreset.toUpperCase();
            dash.leads = computeLeadAnalytics(win);
            dash.opportunities = computeOpportunityAnalytics(win);
            dash.followUps = computeFollowUpAnalytics(win);
            dash.repPerformance = computeRepPerformance(win);
            return dash;
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to load sales analytics. Please check your permissions and filters.');
        }
    }

    @AuraEnabled(cacheable=true)
    public static LeadAnalytics getLeadAnalytics(String rangePreset, Date customStart, Date customEnd) {
        try {
            return computeLeadAnalytics(resolveDateWindow(rangePreset, customStart, customEnd));
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to load lead analytics.');
        }
    }

    @AuraEnabled(cacheable=true)
    public static OpportunityAnalytics getOpportunityAnalytics(String rangePreset, Date customStart, Date customEnd) {
        try {
            return computeOpportunityAnalytics(resolveDateWindow(rangePreset, customStart, customEnd));
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to load opportunity analytics.');
        }
    }

    @AuraEnabled(cacheable=true)
    public static FollowUpAnalytics getFollowUpAnalytics(String rangePreset, Date customStart, Date customEnd) {
        try {
            return computeFollowUpAnalytics(resolveDateWindow(rangePreset, customStart, customEnd));
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to load follow-up analytics.');
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<RepPerformance> getRepPerformance(String rangePreset, Date customStart, Date customEnd) {
        try {
            return computeRepPerformance(resolveDateWindow(rangePreset, customStart, customEnd));
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to load sales representative performance.');
        }
    }

    private static LeadAnalytics computeLeadAnalytics(DateWindow win) {
        LeadAnalytics la = new LeadAnalytics();
        Datetime startDt = win.startDt;
        Datetime endDt = win.endDt;

        String dateFilter = win.bounded ? ' WHERE CreatedDate >= :startDt AND CreatedDate <= :endDt' : '';

        List<Lead> scopedLeads = Database.query(
            'SELECT Id, Status, Lead_Classification__c, LeadSource, Region__c, IsConverted, Is_Escalated__c ' +
            'FROM Lead' + dateFilter + ' WITH USER_MODE LIMIT 5000'
        );

        for (Lead ld : scopedLeads) {
            la.totalLeads += 1;
            la.newLeadsInRange += 1;

            if (ld.IsConverted == true) {
                la.convertedLeads += 1;
            }
            if (ld.Is_Escalated__c == true) {
                la.escalatedLeads += 1;
            }

            String cls = String.isBlank(ld.Lead_Classification__c) ? 'Unscored' : ld.Lead_Classification__c;
            incrementMap(la.byClassification, cls);
            if (cls == 'Hot') { la.hotLeads += 1; }
            else if (cls == 'Warm') { la.warmLeads += 1; }
            else if (cls == 'Cold') { la.coldLeads += 1; }
            else { la.unscoredLeads += 1; }

            incrementMap(la.byStatus, String.isBlank(ld.Status) ? 'Unspecified' : ld.Status);
            incrementMap(la.bySource, String.isBlank(ld.LeadSource) ? 'Unspecified' : ld.LeadSource);
            incrementMap(la.byRegion, String.isBlank(ld.Region__c) ? 'Unspecified' : ld.Region__c);
        }

        la.conversionRate = percent(la.convertedLeads, la.totalLeads);
        return la;
    }

    private static OpportunityAnalytics computeOpportunityAnalytics(DateWindow win) {
        OpportunityAnalytics oa = new OpportunityAnalytics();
        Date startD = win.startDate;
        Date endD = win.endDate;
        Date today = Date.today();

        String dateFilter = win.bounded ? ' WHERE CloseDate >= :startD AND CloseDate <= :endD' : '';
        List<Opportunity> opps = Database.query(
            'SELECT Id, StageName, Amount, Probability, CloseDate, IsClosed, IsWon, Deal_Health__c ' +
            'FROM Opportunity' + dateFilter + ' WITH USER_MODE LIMIT 5000'
        );

        Map<String, StageMetric> stageMap = new Map<String, StageMetric>();
        Decimal sumAllAmounts = 0;
        Integer countWithAmount = 0;

        for (Opportunity opp : opps) {
            Decimal amt = opp.Amount == null ? 0 : opp.Amount;
            Decimal prob = opp.Probability == null ? 0 : opp.Probability;
            Decimal weighted = (amt * prob / 100).setScale(2, RoundingMode.HALF_UP);
            String st = String.isBlank(opp.StageName) ? 'Unspecified' : opp.StageName;

            if (opp.Amount != null) {
                sumAllAmounts += amt;
                countWithAmount += 1;
            }

            if (!stageMap.containsKey(st)) {
                stageMap.put(st, new StageMetric(st));
            }
            StageMetric sm = stageMap.get(st);
            sm.dealCount += 1;
            sm.totalAmount += amt;
            if (opp.IsClosed != true) {
                sm.weightedAmount += weighted;
            }

            if (opp.IsWon == true) {
                oa.wonCount += 1;
                oa.closedWonRevenue += amt;
            } else if (opp.IsClosed == true) {
                oa.lostCount += 1;
                oa.closedLostRevenue += amt;
            } else {
                oa.openOpportunities += 1;
                oa.pipelineRevenue += amt;
                oa.weightedPipelineRevenue += weighted;
                if (opp.CloseDate != null && opp.CloseDate < today) {
                    oa.overdueOpportunities += 1;
                }
                String health = String.isBlank(opp.Deal_Health__c) ? 'Healthy' : opp.Deal_Health__c;
                incrementMap(oa.byDealHealth, health);
            }
        }

        oa.pipelineRevenue = oa.pipelineRevenue.setScale(2, RoundingMode.HALF_UP);
        oa.weightedPipelineRevenue = oa.weightedPipelineRevenue.setScale(2, RoundingMode.HALF_UP);
        oa.closedWonRevenue = oa.closedWonRevenue.setScale(2, RoundingMode.HALF_UP);
        oa.closedLostRevenue = oa.closedLostRevenue.setScale(2, RoundingMode.HALF_UP);
        oa.averageOpportunityAmount = (countWithAmount > 0)
            ? (sumAllAmounts / countWithAmount).setScale(2, RoundingMode.HALF_UP)
            : 0;
        oa.winRate = percent(oa.wonCount, oa.wonCount + oa.lostCount);
        oa.byStage = stageMap.values();
        return oa;
    }

    private static FollowUpAnalytics computeFollowUpAnalytics(DateWindow win) {
        FollowUpAnalytics fa = new FollowUpAnalytics();
        String prefixPattern = FollowUpService.TASK_SUBJECT_PREFIX + '%';
        Datetime startDt = win.startDt;
        Datetime endDt = win.endDt;
        Datetime nowDt = FollowUpService.now();

        String dateFilter = win.bounded ? ' AND CreatedDate >= :startDt AND CreatedDate <= :endDt' : '';
        List<Task> tasks = Database.query(
            'SELECT Id, Status, Priority, IsClosed, ActivityDate, Follow_Up_Due_At__c ' +
            'FROM Task ' +
            'WHERE Subject LIKE :prefixPattern' + dateFilter +
            ' WITH USER_MODE LIMIT 5000'
        );

        for (Task t : tasks) {
            String prio = String.isBlank(t.Priority) ? 'Normal' : t.Priority;
            incrementMap(fa.byPriority, prio);

            if (t.IsClosed == true || t.Status == FollowUpService.STATUS_COMPLETED) {
                fa.completedTasks += 1;
            } else if (t.Status != FollowUpService.STATUS_CANCELLED) {
                fa.openTasks += 1;
                Boolean isOverdue = (t.Follow_Up_Due_At__c != null && t.Follow_Up_Due_At__c < nowDt)
                    || (t.Follow_Up_Due_At__c == null && t.ActivityDate != null && t.ActivityDate < Date.today());
                if (isOverdue) {
                    fa.overdueTasks += 1;
                }
            }
        }

        fa.escalatedLeads = [
            SELECT COUNT()
            FROM Lead
            WHERE Is_Escalated__c = true AND IsConverted = false
            WITH USER_MODE
        ];
        fa.completionRate = percent(fa.completedTasks, fa.openTasks + fa.completedTasks);
        return fa;
    }

    private static List<RepPerformance> computeRepPerformance(DateWindow win) {
        Map<Id, RepPerformance> reps = new Map<Id, RepPerformance>();
        Datetime startDt = win.startDt;
        Datetime endDt = win.endDt;
        Date startD = win.startDate;
        Date endD = win.endDate;
        Datetime nowDt = FollowUpService.now();
        String prefixPattern = FollowUpService.TASK_SUBJECT_PREFIX + '%';

        String leadDate = win.bounded ? ' WHERE CreatedDate >= :startDt AND CreatedDate <= :endDt' : '';
        for (Lead ld : (List<Lead>) Database.query(
            'SELECT OwnerId, Owner.Name, IsConverted FROM Lead' + leadDate + ' WITH USER_MODE LIMIT 5000'
        )) {
            RepPerformance rp = getOrCreateRep(reps, ld.OwnerId, ld.Owner == null ? 'Queue/Unassigned' : ld.Owner.Name);
            rp.leadsOwned += 1;
            if (ld.IsConverted == true) {
                rp.convertedLeads += 1;
            }
        }

        String oppDate = win.bounded ? ' WHERE CloseDate >= :startD AND CloseDate <= :endD' : '';
        for (Opportunity opp : (List<Opportunity>) Database.query(
            'SELECT OwnerId, Owner.Name, Amount, IsClosed, IsWon FROM Opportunity' + oppDate + ' WITH USER_MODE LIMIT 5000'
        )) {
            RepPerformance rp = getOrCreateRep(reps, opp.OwnerId, opp.Owner == null ? 'Unknown' : opp.Owner.Name);
            Decimal amt = opp.Amount == null ? 0 : opp.Amount;
            if (opp.IsWon == true) {
                rp.wonRevenue += amt;
            } else if (opp.IsClosed != true) {
                rp.openOpportunities += 1;
                rp.pipelineAmount += amt;
            }
        }

        String taskDate = win.bounded ? ' AND CreatedDate >= :startDt AND CreatedDate <= :endDt' : '';
        for (Task t : (List<Task>) Database.query(
            'SELECT OwnerId, Owner.Name, Status, IsClosed, ActivityDate, Follow_Up_Due_At__c ' +
            'FROM Task WHERE Subject LIKE :prefixPattern' + taskDate + ' WITH USER_MODE LIMIT 5000'
        )) {
            RepPerformance rp = getOrCreateRep(reps, t.OwnerId, t.Owner == null ? 'Unknown' : t.Owner.Name);
            if (t.IsClosed == true || t.Status == FollowUpService.STATUS_COMPLETED) {
                rp.completedFollowUps += 1;
            } else if (t.Status != FollowUpService.STATUS_CANCELLED) {
                Boolean overdue = (t.Follow_Up_Due_At__c != null && t.Follow_Up_Due_At__c < nowDt)
                    || (t.Follow_Up_Due_At__c == null && t.ActivityDate != null && t.ActivityDate < Date.today());
                if (overdue) {
                    rp.overdueFollowUps += 1;
                }
            }
        }

        List<RepPerformance> results = new List<RepPerformance>();
        for (RepPerformance rp : reps.values()) {
            rp.conversionRate = percent(rp.convertedLeads, rp.leadsOwned);
            rp.pipelineAmount = rp.pipelineAmount.setScale(2, RoundingMode.HALF_UP);
            rp.wonRevenue = rp.wonRevenue.setScale(2, RoundingMode.HALF_UP);
            results.add(rp);
            if (results.size() >= MAX_REPS) {
                break;
            }
        }
        return results;
    }

    @TestVisible
    private static DateWindow resolveDateWindow(String rangePreset, Date customStart, Date customEnd) {
        if (String.isBlank(rangePreset) || rangePreset.trim().equalsIgnoreCase(RANGE_ALL)) {
            return new DateWindow(null, null);
        }

        String key = rangePreset.trim().toUpperCase();
        Date today = Date.today();

        if (key == RANGE_TODAY) {
            return new DateWindow(today, today);
        }
        if (key == RANGE_THIS_WEEK) {
            Date weekStart = today.toStartOfWeek();
            return new DateWindow(weekStart, weekStart.addDays(6));
        }
        if (key == RANGE_THIS_MONTH) {
            Date monthStart = today.toStartOfMonth();
            return new DateWindow(monthStart, monthStart.addMonths(1).addDays(-1));
        }
        if (key == RANGE_THIS_QUARTER) {
            Integer qStartMonth = (((today.month() - 1) / 3) * 3) + 1;
            Date qStart = Date.newInstance(today.year(), qStartMonth, 1);
            return new DateWindow(qStart, qStart.addMonths(3).addDays(-1));
        }
        if (key == RANGE_THIS_YEAR) {
            return new DateWindow(Date.newInstance(today.year(), 1, 1), Date.newInstance(today.year(), 12, 31));
        }
        if (key == RANGE_CUSTOM) {
            if (customStart == null || customEnd == null) {
                throw safeException('Start date and end date are required for a custom date range.');
            }
            if (customStart > customEnd) {
                throw safeException('Start date must be on or before end date.');
            }
            return new DateWindow(customStart, customEnd);
        }

        throw safeException('Unsupported date range filter: ' + rangePreset);
    }

    private static RepPerformance getOrCreateRep(Map<Id, RepPerformance> reps, Id ownerId, String name) {
        if (!reps.containsKey(ownerId)) {
            reps.put(ownerId, new RepPerformance(ownerId, name));
        }
        return reps.get(ownerId);
    }

    private static void incrementMap(Map<String, Integer> target, String key) {
        Integer curr = target.get(key);
        target.put(key, curr == null ? 1 : curr + 1);
    }

    private static Decimal percent(Integer numerator, Integer denominator) {
        if (numerator == null || denominator == null || denominator <= 0) {
            return 0;
        }
        return (Decimal.valueOf(numerator) * 100 / Decimal.valueOf(denominator)).setScale(2, RoundingMode.HALF_UP);
    }

    private static AuraHandledException safeException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
