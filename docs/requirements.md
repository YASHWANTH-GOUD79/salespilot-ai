# SalesPilot AI — Requirements Specification

**Document Version:** 1.0  
**Phase:** Phase 3 — Architecture and Database Design  
**Project:** SalesPilot AI (AI-Powered Sales & Lead Intelligence Management System)  
**Target Platform:** Salesforce CRM (Developer Edition / compatible org)

---

## 1. Business Problem

Small and medium-sized businesses (SMBs) frequently rely on spreadsheets, disconnected inbox threads, or under-configured CRM setups to manage their sales funnel. This leads to:

1. **Inconsistent lead qualification:** Sales reps prioritize leads by intuition rather than transparent, repeatable criteria.
2. **Slow response times and missed follow-ups:** Without automated task creation and escalation, high-intent leads go cold.
3. **Manual lead routing:** Managers spend excessive time reassigning inbound leads instead of coaching reps.
4. **Limited pipeline visibility:** Leadership lacks real-time insight into deal health, conversion bottlenecks, rep performance, and campaign ROI.
5. **Unstructured customer intelligence:** Notes, objections, and call takeaways remain scattered across records, preventing consistent next-best-action guidance.
6. **Over-reliance on fragile AI tools:** Solutions that depend solely on external AI APIs break whenever rate limits, network errors, or budget caps occur.

---

## 2. Project Objectives

1. Deliver a **Salesforce-native** sales and lead intelligence application built on standard CRM objects, extended only where business requirements justify custom objects.
2. Provide an **explainable, configurable 0–100 lead scoring engine** driven by Custom Metadata Types—independent of external AI.
3. Automate **lead routing, follow-up task creation, reminders, and manager escalation** without duplicating logic across Apex and Flows.
4. Offer an **optional, provider-independent AI Sales Assistant** with strict response validation, human-in-the-loop approval, privacy controls, and deterministic fallback.
5. Enable **role-based access** for Sales Administrators, Sales Managers, and Sales Representatives with CRUD, FLS, and record-level sharing enforcement.
6. Provide **real-time executive analytics** via Lightning Web Components, Salesforce Reports, and Dashboards.
7. Maintain **enterprise engineering standards** suitable for Skillwallet assessment and Salesforce Developer interviews (bulk-safe Apex, ≥85% test coverage with meaningful assertions, clean Git history, complete documentation).

---

## 3. Target Users & Personas

| Persona | Role | Primary Goals |
| :--- | :--- | :--- |
| **Sales Administrator** | System Owner / Admin | Configure scoring weights, assignment rules, follow-up policies, AI provider settings, Named Credentials, permission sets, and monitor AI usage logs. |
| **Sales Manager** | Team Leader | Monitor team KPIs, quotas, pipeline health, overdue follow-up escalations, campaign ROI, and review high-priority leads and rep performance. |
| **Sales Representative** | Individual Contributor | Capture/update leads, review lead scores and explanations, log interactions, manage follow-up tasks, progress opportunities, and use AI-assisted drafts (with human review). |

---

## 4. Functional Requirements

### Module A: Lead Management
- **FR-A1:** Users can create, view, edit, and search Lead records with source tracking and ownership.
- **FR-A2:** The system supports bulk lead import (CSV / Data Import Wizard / Data Loader) safely without hitting governor limits.
- **FR-A3:** The system detects potential duplicate leads by normalized email and/or company + phone match and sets `Duplicate_Flag__c` with clear user warning.
- **FR-A4:** Lead status transitions follow defined business stages (`Open - Not Contacted` → `Working - Contacted` → `Qualified` / `Unqualified`).
- **FR-A5:** Qualified leads convert into standard `Account`, `Contact`, and optional `Opportunity` records, preserving `Originating_Lead_Score__c` on the Opportunity.

### Module B: Intelligent Lead Scoring
- **FR-B1:** Calculate a deterministic score from `0` to `100` for every Lead using configurable weights in `Lead_Scoring_Rule__mdt`.
- **FR-B2:** Default scoring weights:
  - Budget Fit: **30 points**
  - Customer Interest: **30 points**
  - Purchase Timeline: **20 points**
  - Engagement: **20 points**
- **FR-B3:** Classify Leads automatically: `Hot` (75–100), `Warm` (45–74), `Cold` (0–44), or `Unscored` (when required scoring inputs are missing).
- **FR-B4:** Generate a human-readable `Score_Explanation__c` and `Priority_Recommendation__c`, and persist scoring snapshots in `Lead_Insight__c`.
- **FR-B5:** Support automatic scoring on Lead create/update and manual recalculation from the UI.
- **FR-B6:** External AI must **never** be required for mandatory lead scoring calculations.

### Module C: Opportunity Management
- **FR-C1:** Create and manage Opportunities with stage tracking, `Amount`, `CloseDate`, and pipeline board visualization.
- **FR-C2:** Calculate `Deal_Health__c` (`Healthy`, `At Risk`, `Critical`) and `Deal_Health_Score__c` based on inactivity, close date proximity, and stage progression.
- **FR-C3:** Capture `Loss_Reason__c` when an Opportunity moves to `Closed Lost` (enforced via Validation Rule).
- **FR-C4:** Surface won/lost deal analysis and revenue pipeline summaries.

### Module D: Sales Follow-up Automation
- **FR-D1:** Automatically create follow-up `Task` records for new or newly qualified Leads based on `Follow_Up_Policy__mdt` SLAs.
- **FR-D2:** Track due dates, overdue tasks, and completion status in the `followUpManager` LWC.
- **FR-D3:** Run scheduled batch processing (`SalesFollowUpBatch` / `SalesReminderScheduler`) to flag overdue follow-ups and escalate stalled high-priority Leads to the owner's manager.
- **FR-D4:** Maintain complete follow-up history through standard `Task`/`Event` and `Sales_Interaction__c`.

### Module E: AI Sales Assistant
- **FR-E1:** Provide on-demand AI analysis for: Lead analysis, customer summary, follow-up email draft, recommended next actions, objection analysis, opportunity risk summary, and sales performance summary.
- **FR-E2:** Validate every external AI JSON response against a strict schema in `AIResponseValidator` before displaying or storing it.
- **FR-E3:** Require explicit **human approval** before saving AI drafts or acting on recommendations. AI must **never** automatically send emails, change Opportunity stages, or perform irreversible CRM updates.
- **FR-E4:** Log every AI request in `AI_Usage_Log__c` without storing PII or confidential CRM content.
- **FR-E5:** When AI is disabled, misconfigured, rate-limited, timed out, or returns invalid data, fall back automatically to Salesforce-native deterministic rules (`RuleBasedFallbackProvider`).

### Module F: Campaign Management
- **FR-F1:** Create and manage Campaigns with `Channel__c` and `Target_Leads__c`.
- **FR-F2:** Attribute Leads to Campaigns via standard `CampaignMember` and `Primary_Campaign__c` lookup.
- **FR-F3:** Report campaign lead volume, conversion rate, and pipeline/closed revenue attribution.

### Module G: Sales Team Management
- **FR-G1:** Auto-assign Leads using configurable `Lead_Assignment_Rule__mdt` criteria (region, industry, lead source, score threshold).
- **FR-G2:** Track periodic quotas (revenue, qualified leads, conversion rate) using `Sales_Target__c`.
- **FR-G3:** Provide rep performance metrics, follow-up completion rates, and target attainment on manager dashboards.

### Module H: Executive Analytics
- **FR-H1:** Display real-time KPIs: Total Leads, Qualified Leads, Hot Leads, Active Opportunities, Pipeline Revenue, Closed Revenue, Conversion %, Sales Rep Performance, and Campaign Performance.
- **FR-H2:** Support drill-down via native Salesforce Reports & Dashboards and interactive LWC charts/cards.

---

## 5. Non-Functional Requirements

| Category | Requirement |
| :--- | :--- |
| **Performance & Scalability** | All Apex triggers, services, and batch jobs must be bulk-safe (support 200+ records per DML batch) with zero SOQL/DML inside loops. |
| **Governor Limits** | Respect synchronous and asynchronous Salesforce CPU, heap, SOQL (100/200), DML (150), and callout (100) limits. |
| **Security & Privacy** | Enforce `with sharing`, user-mode SOQL/DML (`WITH USER_MODE` / `AccessLevel.USER_MODE`), CRUD/FLS checks, Named Credentials, and zero hardcoded secrets. Never log PII in `AI_Usage_Log__c`. |
| **Reliability & Resilience** | Core CRM operations (Leads, Scoring, Assignment, Opportunities, Follow-ups, Analytics) remain 100% functional if external AI providers are unreachable. |
| **Maintainability** | Separation of concerns across thin controllers, domain services, trigger handlers, provider adapters, and configurable Custom Metadata Types. |
| **Usability & Accessibility** | SLDS-compliant responsive Lightning UI with loading spinners, empty states, clear error messages, keyboard-accessible controls, and confirmation dialogs for destructive actions. |
| **Testability** | Meaningful Apex unit tests for all services, controllers, triggers, batch, scheduler, and callout mocks (`HttpCalloutMock`), targeting **≥85% code coverage**. |

---

## 6. Core Business Workflows

1. **Inbound Lead → Score → Assign → Follow-up:**
   Lead created → Duplicate check runs → Deterministic scoring computes `Lead_Score__c` & `Lead_Classification__c` → Assignment rule routes Lead to owner/queue → Follow-up `Task` created per SLA → Hot Lead notifies owner & manager.
2. **Interaction → Re-score → AI Assistance:**
   Sales rep logs `Sales_Interaction__c` → `Engagement_Count__c` updates → Lead score recalculates → Rep requests AI analysis (optional) → Response validated → Human reviews/approves recommendation → Stored in `Lead_Insight__c`.
3. **Qualification → Conversion → Opportunity Tracking:**
   Qualified Lead converts to Account, Contact, and Opportunity → `Originating_Lead_Score__c` carried over → Deal health monitored → Stage changes trigger notifications → Closed Won updates reporting/attainment; Closed Lost requires `Loss_Reason__c`.
4. **Overdue Follow-up Escalation:**
   Scheduled daily job inspects overdue open Tasks / stalled Hot Leads → Flags `Is_Escalated__c` → Sends manager escalation notification → Surfaces on Manager Dashboard.

---

## 7. Acceptance Criteria

- [ ] A Lead created with Budget Fit = `High`, Interest = `High`, Timeline = `Immediate`, and ≥3 interactions scores between `75` and `100` (`Hot`) with a populated `Score_Explanation__c`.
- [ ] Bulk inserting 200 Leads succeeds with zero governor limit exceptions.
- [ ] Changing a weight in `Lead_Scoring_Rule__mdt` changes calculated scores without code edits.
- [ ] Simulating an AI HTTP 500/timeout/malformed JSON returns a clean fallback analysis and records a failure/fallback entry in `AI_Usage_Log__c` without crashing the UI.
- [ ] A Sales Representative cannot view or edit `AI_Configuration__mdt` settings, other reps' `Sales_Target__c` records, or `AI_Usage_Log__c` records.
- [ ] Apex test suite passes with ≥85% coverage and meaningful positive, negative, bulk, security, and mock callout assertions.

---

## 8. Assumptions & Unresolved Decisions

### Assumptions
- Deployment targets a single **Salesforce Developer Edition** org (standard licenses, no paid Einstein/Shield add-ons required).
- Multi-currency is **not** enabled; single org currency is assumed.
- Lead auto-assignment uses active Salesforce Users or a designated Queue (fallback to default owner if no rule matches).
- Free-tier external AI API (e.g., Google Gemini API or Cloudflare Workers AI) may have strict rate limits; AI calls are strictly user-initiated or explicitly queued, never triggered per record in bulk triggers.

### Unresolved Decisions (Confirm before Phase 4 / Phase 8)
1. **Default AI Provider:** Confirm whether to configure **Google Gemini API** (primary candidate) or **Cloudflare Workers AI** during Phase 8.
2. **OWD Sharing Baseline:** Confirm whether `Lead` and `Opportunity` should use `Private` (with Manager/Role Hierarchy sharing) or `Public Read Only`. Current design assumes `Private` for strict least-privilege demonstration.
3. **Territory / Region Values:** Confirm the final picklist values for Lead region/industry routing rules (currently generic placeholders: `North`, `South`, `East`, `West`, `Global`).
