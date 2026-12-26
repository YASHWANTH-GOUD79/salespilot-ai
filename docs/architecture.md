# SalesPilot AI — System Architecture

**Document Version:** 1.0  
**Phase:** Phase 3 — Architecture and Database Design

---

## 1. Architectural Philosophy

SalesPilot AI is a **Salesforce-native, layered enterprise application**. Salesforce acts as the single system of record, security boundary, automation engine, and UI platform. No external database or standalone backend replaces Salesforce.

Core architectural principles:
- **Separation of Concerns:** UI (LWC) → Thin Controllers → Domain Services → Platform Data Layer.
- **Configuration over Hardcoding:** Business weights, routing rules, SLAs, and AI settings live in Custom Metadata Types.
- **Bulk-Safe by Design:** All trigger handlers, services, and batch jobs operate on collections (`List<SObject>`, `Set<Id>`, `Map<Id, SObject>`).
- **AI as an Optional Copilot:** External AI is decoupled via an adapter interface (`AIProvider`), isolated from synchronous triggers, validated strictly, and backed by deterministic Salesforce rules.
- **Defense in Depth:** `with sharing`, user-mode SOQL/DML, FLS/CRUD enforcement, Named Credentials, and zero secret storage in code/metadata.

---

## 2. High-Level System Architecture

```mermaid
flowchart TB
    subgraph Users["Users & Personas"]
        Admin["Sales Administrator"]
        Mgr["Sales Manager"]
        Rep["Sales Representative"]
    end

    subgraph UI["Presentation Layer (Lightning Experience)"]
        LWCs["Lightning Web Components (11 Modules)<br/>SLDS • Lightning Data Service • Responsive UI"]
        Reports["Native Salesforce Reports & Dashboards"]
    end

    subgraph Controllers["Controller Layer (Thin @AuraEnabled Apex)"]
        LC["LeadController"]
        OC["OpportunityController"]
        AC["AIAnalysisController"]
    end

    subgraph Services["Business Service Layer (Bulk-Safe Apex)"]
        LSS["LeadScoringService"]
        LAS["LeadAssignmentService"]
        LDS["LeadDuplicateService"]
        FUS["FollowUpService"]
        SAS["SalesAnalyticsService"]
        AUS["AIUsageService"]
    end

    subgraph Automation["Automation Layer"]
        Triggers["Apex Triggers<br/>(LeadTriggerHandler, OpportunityTriggerHandler)"]
        Batch["Async Apex<br/>(SalesFollowUpBatch, SalesReminderScheduler)"]
        Flows["Declarative Flows (6 Flows)<br/>Notifications, Tasks, Closed-Won Updates"]
    end

    subgraph Data["Salesforce Data & Metadata Layer"]
        Std["Standard Objects<br/>Lead • Account • Contact • Opportunity<br/>Campaign • Task • Event • User"]
        Cust["Custom Objects<br/>Lead_Insight__c • Sales_Interaction__c<br/>Sales_Target__c • AI_Usage_Log__c"]
        CMDT["Custom Metadata Types<br/>Lead_Scoring_Rule__mdt • Lead_Assignment_Rule__mdt<br/>AI_Configuration__mdt • Follow_Up_Policy__mdt"]
    end

    subgraph AI["AI Integration Layer (Optional)"]
        Factory["AIProviderFactory"]
        Interface["AIProvider (Interface)"]
        Validator["AIResponseValidator"]
        Gemini["GeminiAIProvider"]
        CF["CloudflareAIProvider"]
        Fallback["RuleBasedFallbackProvider"]
        NC["Salesforce Named Credential<br/>(TLS + Secure Auth)"]
        ExtAI["External LLM API<br/>(Gemini / Cloudflare Workers AI)"]
    end

    Users --> UI
    LWCs --> Controllers
    LWCs --> SAS
    Controllers --> Services
    Triggers --> Services
    Batch --> FUS
    Services --> Data
    Flows --> Data
    AC --> Factory
    Factory --> Interface
    Interface --> Gemini
    Interface --> CF
    Interface --> Fallback
    Gemini --> NC --> ExtAI
    CF --> NC
    Gemini --> Validator
    CF --> Validator
    Validator --> AUS
    Fallback --> AUS
    AUS --> Cust
```

---

## 3. Layer Responsibilities

### 3.1 Presentation Layer
- **11 Lightning Web Components** organized into cohesive workspaces (Dashboard, Lead Management, Lead Detail Workspace, Score Card, AI Assistant, Insights Panel, Pipeline Board, Follow-up Manager, Campaign Analytics, Forecast Dashboard, Team Performance).
- Uses **Lightning Data Service (LDS)** (`getRecord`, `updateRecord`, `createRecord`) for single-record operations where appropriate, and `@AuraEnabled(cacheable=true)` Apex for complex aggregations, scoring actions, and pipeline/analytics queries.
- Native **Salesforce Reports & Dashboards** complement LWC views for exportable, schedule-ready reporting.

### 3.2 Controller Layer
Thin `@AuraEnabled` Apex controllers (`LeadController`, `OpportunityController`, `AIAnalysisController`) responsible **only** for:
1. Input validation and parameter normalization.
2. Enforcing access checks / user-mode execution.
3. Delegating work to Service classes.
4. Mapping errors to clean, non-sensitive `AuraHandledException` messages.

Controllers **never** contain complex scoring math, SOQL loops, or direct HTTP callout construction.

### 3.3 Business Service Layer
Reusable, stateless, bulk-safe service classes:
- `LeadScoringService` — Evaluates `Lead_Scoring_Rule__mdt`, computes 0–100 scores, classifies Leads, builds explanations and priority recommendations, creates `Lead_Insight__c` snapshots.
- `LeadAssignmentService` — Matches Leads against `Lead_Assignment_Rule__mdt` in priority order and assigns owners (Users/Queues).
- `LeadDuplicateService` — Checks duplicate Leads in bulk via indexed/normalized email and company+phone matching.
- `FollowUpService` — Applies `Follow_Up_Policy__mdt` SLAs, creates follow-up tasks, detects overdue items, and triggers manager escalation.
- `SalesAnalyticsService` — Aggregates KPIs, pipeline health, conversion rates, campaign attribution, and rep quota attainment using aggregate SOQL.
- `AIUsageService` — Records sanitized telemetry in `AI_Usage_Log__c` and enforces daily org-level rate limits.

### 3.4 Automation Layer (Strict No-Duplication Split)
- **Apex Triggers handle:** Bulk-safe scoring, duplicate detection, lead assignment, engagement aggregation, and deal health calculations.
- **Declarative Flows handle:** User notifications (Custom Notifications / Emails), declarative follow-up task orchestration when triggered by lifecycle events, stage-change alerts, and post-Closed-Won reporting flag updates.
- **Scheduled/Batch Apex handles:** Daily org-wide overdue follow-up scans, bulk escalations, and stale-deal health recalculations.

### 3.5 AI Integration Layer
- Fully decoupled via `AIProvider` interface and `AIProviderFactory`.
- Reads active provider settings from `AI_Configuration__mdt`.
- Calls external APIs strictly through **Salesforce Named Credentials** (`callout:<NamedCredentialName>/...`)—no hardcoded URLs or keys.
- All responses pass through `AIResponseValidator` (JSON parse, required keys, type checks, length limits, safe text sanitization) before returning to LWC or storing in `Lead_Insight__c`.
- On any failure (disabled, quota reached, HTTP error, timeout, invalid JSON), `RuleBasedFallbackProvider` immediately produces a deterministic Salesforce-native response and marks `Fallback_Used__c = true` in `AI_Usage_Log__c`.

---

## 4. External API Communication & Resilience

| Concern | Architectural Control |
| :--- | :--- |
| **Authentication** | Salesforce Named Credentials + External Credentials (no keys in Apex or Custom Metadata). |
| **Timeouts** | Configurable `Timeout_Ms__c` (default `10000` ms, capped below Salesforce 120s limit). |
| **Rate Limits** | Pre-call check via `AIUsageService` against `Daily_Rate_Limit__c` in `AI_Configuration__mdt`; HTTP `429` triggers immediate fallback (no blind retry storms). |
| **Safe Retries** | Only idempotent read-only analysis callouts may retry once on transient `502/503/504`; no retries on `4xx` or timeouts. |
| **Payload Privacy** | Strip emails, phone numbers, street addresses, and internal IDs before outbound AI callout. Send only anonymized business context (industry, budget band, timeline, interest level, summarized objection). |
| **Auditability** | Log provider, feature, HTTP status, latency, tokens, error code, and fallback flag in `AI_Usage_Log__c`. Never log raw PII or secrets. |

---

## 5. Error Handling Strategy

1. **User-Facing Layer (LWC):** Clear SLDS toast/inline alerts with actionable guidance; never expose Apex stack traces or internal API payloads.
2. **Service / Controller Layer:** Catch specific exceptions (`DmlException`, `QueryException`, `CalloutException`, `JSONException`), log safe diagnostic context where needed, and rethrow user-friendly `AuraHandledException` messages.
3. **Partial DML Failures:** Bulk async/batch jobs use `Database.insert/update(..., false)` and report/log per-record failures without aborting healthy records.
4. **AI Failures:** Gracefully degraded to `RuleBasedFallbackProvider` with an informational badge in the UI (`"Generated using Salesforce-native rules (AI unavailable)"`).

---

## 6. Scalability Considerations

- **Trigger Recursion Guard:** Static `Set<Id>` guard inside `LeadTriggerHandler` prevents cascading re-entry during updates/assignment.
- **Query Selectivity:** Index/filter on `Email`, `Status`, `OwnerId`, `Last_Scored_Date__c`, `CreatedDate`, and custom lookup fields to prevent non-selective query errors on large volumes.
- **Async Offloading:** Overdue scans and mass recalculations run via `Database.Batchable<SObject>` (`SalesFollowUpBatch`, default scope `200`).
- **UI Pagination & Lazy Loading:** LWC tables (`leadManagement`, `followUpManager`) enforce server-side pagination/limits (default 25–50 rows) and SOQL `LIMIT`/`OFFSET` or cursor patterns.
- **Aggregate SOQL:** `SalesAnalyticsService` computes KPIs via `COUNT()`, `SUM()`, and `GROUP BY` instead of pulling raw record sets into Apex memory.
- **Caching:** Read-only dashboard/metadata queries use `@AuraEnabled(cacheable=true)` and `Custom Metadata` cached via platform `getAll()` (zero SOQL queries consumed).

---

## 7. Assumptions & Architectural Decisions

- **Decision 1:** Use **Custom Metadata Types** instead of Custom Settings for scoring weights, assignment rules, AI config, and follow-up policies because they are deployable via Git/SFDX without post-deploy manual data entry.
- **Decision 2:** Keep **AI calls strictly asynchronous/on-demand from LWC** (never inside triggers) because Salesforce prohibits synchronous HTTP callouts in triggers and bulk imports must remain fast and deterministic.
- **Decision 3:** Store scoring snapshots & AI insights together in `Lead_Insight__c` differentiated by `Insight_Type__c` (`Score Snapshot`, `AI Lead Analysis`, `Email Draft`, `Objection Analysis`, `Next Action`) to avoid proliferating redundant custom objects.
