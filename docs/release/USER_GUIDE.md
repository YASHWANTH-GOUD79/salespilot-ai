# SalesPilot AI — User Guide (v1.0)

## Getting Started

1. Open **App Launcher** (9-dot menu) in Salesforce Lightning.
2. Search for and select **SalesPilot AI**.
3. Use the top navigation bar to move between workspaces.

## Workspaces

1. **SalesPilot Dashboard:** Executive KPI cards, Lead/Opportunity/Follow-Up breakdowns, pipeline chart, and date-range filters (`Today`, `This Week`, `This Month`, `This Quarter`, `This Year`, `All Time`, or custom dates).
2. **Leads Workspace:** Search, filter, sort, create, and edit Leads. Click a Lead to inspect its deterministic score (0–100), classification (`Hot`, `Warm`, `Cold`, `Unscored`), explanation, duplicate warnings, and interaction timeline.
3. **Opportunity Pipeline:** Interactive stage-grouped Kanban board with stage totals, deal health cards (`Healthy`, `At Risk`, `Critical`, `Closed Won`, `Closed Lost`), and validation-aware editing (`Loss_Reason__c` required on `Closed Lost`).
4. **Follow-Up Manager:** View open, completed, overdue, and escalated SalesPilot follow-up Tasks with priority filters (`Hot`, `Warm`, `Cold`). Create, complete, or reschedule follow-ups with exact hourly timestamps.
5. **Team Performance:** Compare representative KPIs, lead conversion rates, pipeline amounts, won revenue, and follow-up execution via leaderboard and charts.
6. **AI Assistant:** Ask sales questions grounded in PII-stripped Salesforce context (`General Sales Guidance`, `Sales Analytics Summary`, `Follow-Up Summary`, or `Lead`/`Opportunity` context when placed on a record page). Responses clearly separate:
   - **Salesforce Database Facts**
   - **AI Recommendations** (advisory only — human review required)
   - **Information Not Available / Notice**

## End-to-End Demo Flow

1. Executive opens **SalesPilot Dashboard** to review live KPIs.
2. Sales rep opens **Leads Workspace** and creates a synthetic Lead with qualification fields (`Budget_Fit__c`, `Customer_Interest__c`, `Purchase_Timeline__c`).
3. Lead scoring and duplicate detection run automatically via `LeadTrigger`.
4. Log a `Sales_Interaction__c` record; `Engagement_Count__c` and Lead score recalculate automatically.
5. Generate and manage a follow-up Task in **Follow-Up Manager**.
6. Convert the Lead / create an Opportunity and inspect deal health in **Opportunity Pipeline**.
7. Return to **SalesPilot Dashboard** and **Team Performance** to see updated metrics.
8. Open **AI Assistant** to demonstrate safe-disabled mode (or grounded NVIDIA recommendations once manually configured and enabled by an admin).
