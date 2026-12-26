# SalesPilot AI — Lightning Web Components (LWC) Design

**Document Version:** 1.0  
**Phase:** Phase 3 — Architecture and Database Design

---

## 1. UI & UX Design Principles
- Built exclusively with **Salesforce Lightning Design System (SLDS)** components (`lightning-card`, `lightning-datatable`, `lightning-badge`, `lightning-layout`, `lightning-button`, `lightning-modal`, `lightning-spinner`).
- Every component implements:
  - **Loading state** (`lightning-spinner`)
  - **Empty state** (helpful guidance + primary action)
  - **Error state** (inline banner / toast via `ShowToastEvent`, zero stack traces)
  - **Accessibility** (`aria-label`, keyboard navigation, color contrast)
  - **Confirmation dialog** (`LightningConfirm`) before destructive actions
  - **Responsive layout** (desktop, tablet, and compact Lightning pane support)
- Navigation tabs in the **SalesPilot AI** Lightning App:
  `Home` | `Leads` | `Opportunities` | `AI Assistant` | `Follow-ups` | `Campaigns` | `Analytics` | `Team Performance` | `Settings`

---

## 2. Component Hierarchy

```mermaid
flowchart TD
    App["SalesPilot AI Lightning App"]

    App --> Home["salesPilotDashboard (Home & Executive KPIs)"]
    App --> Leads["leadManagement (Leads List, Search, Filter, Bulk Actions)"]
    App --> LeadDetail["leadDetailWorkspace (Lead Record Workspace)"]
    App --> Pipeline["salesPipelineBoard (Opportunities Kanban / Board)"]
    App --> FollowUps["followUpManager (Tasks & Escalations)"]
    App --> Campaigns["campaignAnalytics (Campaign Attribution & ROI)"]
    App --> Forecast["salesForecastDashboard (Revenue & Pipeline Forecast)"]
    App --> Team["teamPerformance (Rep Quotas & Attainment)"]
    App --> StandaloneAI["aiSalesAssistant (Standalone AI Tab)"]

    LeadDetail --> ScoreCard["leadScoreCard (Child: 0-100 Gauge & Breakdown)"]
    LeadDetail --> Insights["leadInsightsPanel (Child: Snapshots & Approval)"]
    LeadDetail --> EmbeddedAI["aiSalesAssistant (Child: Context-Aware Copilot)"]
```

---

## 3. Component Inventory & Responsibilities (11 LWCs)

| Component Name | Placement | Data Source / Apex | Core Responsibilities |
| :--- | :--- | :--- | :--- |
| `salesPilotDashboard` | Home / Analytics App Page | `SalesAnalyticsService` (`cacheable=true`) | KPI cards (Total, Qualified, Hot Leads, Active Opps, Pipeline & Closed Revenue, Conversion %), lead classification breakdown, top alerts, quick navigation. |
| `leadManagement` | Leads Tab | `LeadController` | Search, multi-filter (Status, Classification, Source, Duplicate), sortable `lightning-datatable`, server-side pagination (25 rows/page), inline new-lead modal, manual bulk rescore, delete with `LightningConfirm`. |
| `leadDetailWorkspace` | Lead Record Page / Workspace | LDS (`getRecord`) + `LeadController` | Unified 360° workspace hosting Lead summary header, scoring inputs edit panel, interaction logger, and child components (`leadScoreCard`, `leadInsightsPanel`, `aiSalesAssistant`). |
| `leadScoreCard` | Child of `leadDetailWorkspace` (also standalone on Record Page) | `@api leadRecord` / `LeadController.recalculateLeadScore` | Visual 0–100 score ring/bar, classification badge (`Hot`/`Warm`/`Cold`/`Unscored`), factor breakdown (Budget 30, Interest 30, Timeline 20, Engagement 20), explanation text, and **Recalculate Score** action. |
| `aiSalesAssistant` | AI Assistant Tab & Child of `leadDetailWorkspace` | `AIAnalysisController` | User-triggered AI feature selector (Lead Analysis, Customer Summary, Email Draft, Next Actions, Objection Analysis, Opportunity Risk, Performance Summary). Displays **External AI** vs **Rule-Based Fallback** badge. Includes **Approve & Save** / **Copy Draft** / **Discard** actions—never auto-sends or auto-updates stages. |
| `leadInsightsPanel` | Child of `leadDetailWorkspace` | `LeadController.getLeadInsights` / `updateInsightApproval` | Timeline/list of `Lead_Insight__c` records filtered by type (`Score Snapshot`, AI types) and `Approval_Status__c` with **Approve** / **Reject** controls. |
| `salesPipelineBoard` | Opportunities Tab | `OpportunityController` | Stage-grouped Opportunity board (Prospecting → Qualification → Proposal → Negotiation → Closed Won/Lost), Deal Health badge (`Healthy`/`At Risk`/`Critical`), drag/select stage change with `Loss_Reason__c` prompt when closing Lost. |
| `followUpManager` | Follow-ups Tab | `FollowUpService` (via `LeadController` / task controller methods) | Filterable task list (Due Today, Overdue, Escalated, Upcoming, Completed), quick mark-complete, reschedule due date with confirmation, escalation indicator for managers. |
| `campaignAnalytics` | Campaigns Tab | `SalesAnalyticsService` | Campaign KPIs (Target vs Actual Leads, Conversion %, Pipeline & Closed Revenue), channel breakdown table, filter by status/channel. |
| `salesForecastDashboard` | Analytics Tab | `SalesAnalyticsService` | Pipeline by stage, weighted revenue forecast, closed-won trend, at-risk deal list, win/loss reason breakdown. |
| `teamPerformance` | Team Performance Tab | `SalesAnalyticsService` | Rep leaderboard, `Sales_Target__c` quota vs actual attainment progress bars, follow-up completion rate, active Hot Leads per rep. |

---

## 4. Parent-Child Communication Pattern
- **Parent → Child:** `@api` properties (`recordId`, `leadScore`, `classification`, `objectApiName`, `isEmbedded`).
- **Child → Parent:** Custom DOM events (`scorerecalculated`, `insightapproved`, `insightcreated`, `stageupdated`) so parent workspaces refresh cleanly using `refreshApex()` or `notifyRecordUpdateAvailable()`.
- **Cross-Component Refresh:** Keep components loosely coupled; use Lightning Message Service (LMS) only if two sibling components on the same flexipage need instant sync without a shared parent.

---

## 5. UI State Management
- **Local Reactive State:** Simple component fields (`isLoading`, `errorMessage`, `data`, `filters`, `currentPage`, `selectedRecordId`).
- **LDS Cache:** Single-record reads/edits on `Lead` and `Opportunity` use `lightning/uiRecordApi` so standard page updates stay synchronized automatically.
- **Imperative Apex Calls:** Used strictly for user actions that mutate state or invoke external callouts (e.g., `recalculateLeadScore`, `runAIAnalysis`, `approveInsight`, `updateOpportunityStage`).
- **Zero Sensitive Caching:** AI responses are never persisted to `localStorage` or `sessionStorage`.
