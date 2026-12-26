/**
 * @description Secure, PII-minimized Salesforce context builder for SalesPilot AI.
 *              Strictly enforces:
 *              - with sharing + WITH USER_MODE on all queries
 *              - Reuses FollowUpController and SalesAnalyticsService (no duplicated logic)
 *              - Strips Names, Emails, Phones, Company/Account names, Owner IDs, and Record IDs
 *              - Enforces hard context character limit (MAX_CONTEXT_CHARS = 2400)
 *              - Prepends factual grounding instructions (no fabricated records, human approval required)
 *              - Never executes AI output as Salesforce operations
 */
public with sharing class SalesPilotAIContextService {

    public static final String CTX_LEAD = 'LEAD_CONTEXT';
    public static final String CTX_OPPORTUNITY = 'OPPORTUNITY_CONTEXT';
    public static final String CTX_FOLLOWUP = 'FOLLOWUP_CONTEXT';
    public static final String CTX_ANALYTICS = 'SALES_ANALYTICS_CONTEXT';
    public static final String CTX_GENERAL = 'GENERAL_SALES_CONTEXT';

    public static final Integer MAX_CONTEXT_CHARS = 2400;
    private static final Integer MAX_INTERACTIONS = 5;

    public class ContextResult {
        @AuraEnabled public String contextType;
        @AuraEnabled public String contextText;
        @AuraEnabled public Boolean truncated = false;
        @AuraEnabled public Boolean hasData = false;
        @AuraEnabled public String note;
    }

    /**
     * @description Builds a sanitized, size-capped context block for the requested category.
     */
    @AuraEnabled(cacheable=true)
    public static ContextResult buildContext(String contextType, Id recordId) {
        String normType = String.isBlank(contextType) ? CTX_GENERAL : contextType.trim().toUpperCase();
        try {
            if (normType == CTX_LEAD) {
                return buildLeadContext(recordId);
            }
            if (normType == CTX_OPPORTUNITY) {
                return buildOpportunityContext(recordId);
            }
            if (normType == CTX_FOLLOWUP) {
                return buildFollowUpContext();
            }
            if (normType == CTX_ANALYTICS) {
                return buildAnalyticsContext();
            }
            if (normType == CTX_GENERAL) {
                return buildGeneralContext();
            }
            throw safeException('Unsupported AI context category: ' + normType);
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw safeException('Unable to build authorized AI context. Verify your record access and permissions.');
        }
    }

    /**
     * @description Wraps sanitized CRM context + user question with strict factual grounding rules.
     */
    public static String buildGroundedPrompt(String userQuestion, ContextResult context) {
        if (String.isBlank(userQuestion)) {
            throw safeException('User question is required.');
        }
        String ctxBody = (context == null || String.isBlank(context.contextText))
            ? 'No Salesforce context data was provided.'
            : context.contextText;

        return 'SYSTEM RULES:\n'
            + '- Treat CRM FACTS below as the only verified database facts.\n'
            + '- Clearly separate Database Facts from AI Recommendations.\n'
            + '- Never invent Lead, Opportunity, Task, or revenue figures.\n'
            + '- If requested data is unavailable, state that explicitly.\n'
            + '- All consequential CRM actions (sending emails, changing stages/owners) require human approval.\n\n'
            + 'CRM FACTS:\n' + ctxBody + '\n\n'
            + 'USER QUESTION:\n' + userQuestion.trim();
    }

    private static ContextResult buildLeadContext(Id leadId) {
        validateRecordId(leadId, Lead.SObjectType, 'Lead');
        List<Lead> leads = [
            SELECT Industry, Region__c, LeadSource, Status,
                   Budget_Fit__c, Customer_Interest__c, Purchase_Timeline__c,
                   Engagement_Count__c, Lead_Score__c, Lead_Classification__c,
                   Score_Explanation__c, Priority_Recommendation__c, Is_Escalated__c
            FROM Lead
            WHERE Id = :leadId
            WITH USER_MODE
            LIMIT 1
        ];
        if (leads.isEmpty()) {
            throw safeException('Lead record not found or you do not have access.');
        }
        Lead ld = leads[0];

        List<String> lines = new List<String>{
            'Context: Anonymized Lead Summary (PII excluded)',
            'Status: ' + safeStr(ld.Status),
            'Industry: ' + safeStr(ld.Industry) + ' | Region: ' + safeStr(ld.Region__c) + ' | Source: ' + safeStr(ld.LeadSource),
            'Qualification: Budget=' + safeStr(ld.Budget_Fit__c)
                + ', Interest=' + safeStr(ld.Customer_Interest__c)
                + ', Timeline=' + safeStr(ld.Purchase_Timeline__c)
                + ', EngagementCount=' + safeInt(ld.Engagement_Count__c),
            'Score: ' + safeInt(ld.Lead_Score__c) + '/100 | Classification: ' + safeStr(ld.Lead_Classification__c),
            'Escalated: ' + String.valueOf(ld.Is_Escalated__c == true)
        };
        if (String.isNotBlank(ld.Score_Explanation__c)) {
            lines.add('Score Explanation: ' + ld.Score_Explanation__c.left(350));
        }
        if (String.isNotBlank(ld.Priority_Recommendation__c)) {
            lines.add('Rule Recommendation: ' + ld.Priority_Recommendation__c);
        }

        List<Sales_Interaction__c> interactions = [
            SELECT Interaction_Type__c, Interaction_Date__c, Outcome__c, Sentiment__c, Objection_Category__c
            FROM Sales_Interaction__c
            WHERE Lead__c = :leadId
            WITH USER_MODE
            ORDER BY Interaction_Date__c DESC
            LIMIT :MAX_INTERACTIONS
        ];
        if (!interactions.isEmpty()) {
            lines.add('Recent Interactions (anonymized, count=' + interactions.size() + '):');
            for (Sales_Interaction__c si : interactions) {
                lines.add('- ' + safeStr(si.Interaction_Type__c)
                    + ' | Outcome: ' + safeStr(si.Outcome__c)
                    + ' | Sentiment: ' + safeStr(si.Sentiment__c)
                    + ' | Objection: ' + safeStr(si.Objection_Category__c));
            }
        } else {
            lines.add('Recent Interactions: None accessible.');
        }

        return finalizeResult(CTX_LEAD, String.join(lines, '\n'), true, 'PII excluded (no Name, Email, Phone, Company, or Record ID).');
    }

    private static ContextResult buildOpportunityContext(Id oppId) {
        validateRecordId(oppId, Opportunity.SObjectType, 'Opportunity');
        List<Opportunity> opps = [
            SELECT StageName, Amount, Probability, CloseDate, IsClosed, IsWon,
                   Deal_Health__c, Deal_Health_Score__c, Risk_Summary__c,
                   Loss_Reason__c, Originating_Lead_Score__c, Last_Activity_Date__c
            FROM Opportunity
            WHERE Id = :oppId
            WITH USER_MODE
            LIMIT 1
        ];
        if (opps.isEmpty()) {
            throw safeException('Opportunity record not found or you do not have access.');
        }
        Opportunity opp = opps[0];

        List<String> lines = new List<String>{
            'Context: Anonymized Opportunity Summary (PII excluded)',
            'Stage: ' + safeStr(opp.StageName) + ' | Closed: ' + String.valueOf(opp.IsClosed) + ' | Won: ' + String.valueOf(opp.IsWon),
            'Amount: ' + (opp.Amount == null ? 'Not provided' : String.valueOf(opp.Amount))
                + ' | Probability: ' + safeInt(opp.Probability) + '%'
                + ' | CloseDate: ' + (opp.CloseDate == null ? 'Not provided' : String.valueOf(opp.CloseDate)),
            'Deal Health: ' + safeStr(opp.Deal_Health__c) + ' (' + safeInt(opp.Deal_Health_Score__c) + '/100)',
            'Last Activity Date: ' + (opp.Last_Activity_Date__c == null ? 'None recorded' : String.valueOf(opp.Last_Activity_Date__c))
        };
        if (opp.Originating_Lead_Score__c != null) {
            lines.add('Originating Lead Score: ' + opp.Originating_Lead_Score__c.intValue() + '/100');
        }
        if (String.isNotBlank(opp.Loss_Reason__c)) {
            lines.add('Loss Reason: ' + opp.Loss_Reason__c);
        }
        if (String.isNotBlank(opp.Risk_Summary__c)) {
            lines.add('Risk Factors: ' + opp.Risk_Summary__c.left(400));
        }

        List<Sales_Interaction__c> interactions = [
            SELECT Interaction_Type__c, Outcome__c, Sentiment__c, Objection_Category__c
            FROM Sales_Interaction__c
            WHERE Opportunity__c = :oppId
            WITH USER_MODE
            ORDER BY Interaction_Date__c DESC
            LIMIT :MAX_INTERACTIONS
        ];
        if (!interactions.isEmpty()) {
            lines.add('Recent Interactions (anonymized, count=' + interactions.size() + '):');
            for (Sales_Interaction__c si : interactions) {
                lines.add('- ' + safeStr(si.Interaction_Type__c)
                    + ' | Outcome: ' + safeStr(si.Outcome__c)
                    + ' | Sentiment: ' + safeStr(si.Sentiment__c)
                    + ' | Objection: ' + safeStr(si.Objection_Category__c));
            }
        } else {
            lines.add('Recent Interactions: None accessible.');
        }

        return finalizeResult(CTX_OPPORTUNITY, String.join(lines, '\n'), true, 'PII excluded (no Deal/Account Name or Record ID).');
    }

    private static ContextResult buildFollowUpContext() {
        FollowUpController.FollowUpListResponse resp = FollowUpController.getFollowUpTasks('ALL', 'ALL', null);
        FollowUpController.FollowUpSummary s = resp == null ? new FollowUpController.FollowUpSummary() : resp.summary;

        List<String> lines = new List<String>{
            'Context: Accessible SalesPilot Follow-Up Summary (up to 200 recent Tasks; unrelated Tasks excluded)',
            'Open: ' + s.openCount + ' | Completed: ' + s.completedCount + ' | Overdue: ' + s.overdueCount + ' | Escalated Leads: ' + s.escalatedCount,
            'Priority Mix (Open): Hot=' + s.hotCount + ', Warm=' + s.warmCount + ', Cold=' + s.coldCount
        };

        Integer added = 0;
        if (resp != null && resp.items != null) {
            for (FollowUpController.FollowUpItem it : resp.items) {
                if (!it.isClosed && added < 5) {
                    lines.add('- Class=' + safeStr(it.leadClassification)
                        + ', Priority=' + safeStr(it.priority)
                        + ', Overdue=' + String.valueOf(it.isOverdue)
                        + ', Escalated=' + String.valueOf(it.isEscalated)
                        + ', Due=' + (it.followUpDueAt == null ? safeStr(String.valueOf(it.activityDate)) : String.valueOf(it.followUpDueAt)));
                    added += 1;
                }
            }
        }

        Boolean hasData = (s.openCount + s.completedCount + s.escalatedCount) > 0;
        return finalizeResult(CTX_FOLLOWUP, String.join(lines, '\n'), hasData, 'PII excluded (no Lead names, companies, or IDs).');
    }

    private static ContextResult buildAnalyticsContext() {
        SalesAnalyticsService.ExecutiveDashboard dash = SalesAnalyticsService.getExecutiveDashboard('ALL', null, null);
        SalesAnalyticsService.LeadAnalytics l = dash.leads;
        SalesAnalyticsService.OpportunityAnalytics o = dash.opportunities;
        SalesAnalyticsService.FollowUpAnalytics f = dash.followUps;

        List<String> lines = new List<String>{
            'Context: Aggregate Sales Analytics (All Time; capped at 5,000 records per object)',
            'Leads: Total=' + l.totalLeads + ', Converted=' + l.convertedLeads + ', ConversionRate=' + l.conversionRate + '%'
                + ' | Hot=' + l.hotLeads + ', Warm=' + l.warmLeads + ', Cold=' + l.coldLeads + ', Unscored=' + l.unscoredLeads,
            'Opportunities: Open=' + o.openOpportunities + ', Overdue=' + o.overdueOpportunities
                + ', Pipeline=' + o.pipelineRevenue + ', Weighted=' + o.weightedPipelineRevenue
                + ', Won=' + o.closedWonRevenue + ', Lost=' + o.closedLostRevenue + ', WinRate=' + o.winRate + '%',
            'Follow-Ups (SalesPilot only): Open=' + f.openTasks + ', Completed=' + f.completedTasks
                + ', Overdue=' + f.overdueTasks + ', CompletionRate=' + f.completionRate + '%, EscalatedLeads=' + f.escalatedLeads
        };

        Boolean hasData = (l.totalLeads + o.openOpportunities + o.wonCount + o.lostCount + f.openTasks + f.completedTasks) > 0;
        return finalizeResult(CTX_ANALYTICS, String.join(lines, '\n'), hasData, 'Aggregate non-PII metrics from SalesAnalyticsService.');
    }

    private static ContextResult buildGeneralContext() {
        return finalizeResult(
            CTX_GENERAL,
            'Context: General SalesPilot AI guidance. No specific CRM records were attached.',
            false,
            'General mode — zero CRM records queried.'
        );
    }

    private static ContextResult finalizeResult(String ctxType, String rawText, Boolean hasData, String note) {
        ContextResult res = new ContextResult();
        res.contextType = ctxType;
        res.hasData = hasData;
        res.note = note;
        if (rawText != null && rawText.length() > MAX_CONTEXT_CHARS) {
            res.contextText = rawText.substring(0, MAX_CONTEXT_CHARS) + '\n[truncated to context limit]';
            res.truncated = true;
        } else {
            res.contextText = rawText;
            res.truncated = false;
        }
        return res;
    }

    private static void validateRecordId(Id recordId, Schema.SObjectType expectedType, String label) {
        if (recordId == null) {
            throw safeException(label + ' ID is required for ' + label + ' context.');
        }
        if (recordId.getSObjectType() != expectedType) {
            throw safeException('Invalid ' + label + ' ID provided.');
        }
    }

    private static String safeStr(String val) {
        return String.isBlank(val) ? 'Not provided' : val;
    }

    private static Integer safeInt(Decimal val) {
        return val == null ? 0 : val.intValue();
    }

    private static AuraHandledException safeException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
