# SalesPilot AI — Apex Architecture & Design

**Document Version:** 1.0  
**Phase:** Phase 3 — Architecture and Database Design

---

## 1. Design Principles
- **Thin Controllers, Fat Services:** `@AuraEnabled` controllers validate input and delegate immediately to domain services.
- **Bulk-Safe Execution:** Every service accepts `List<SObject>` or `Set<Id>`. Zero SOQL or DML inside `for` loops.
- **Secure Sharing:** All classes use `with sharing` and user-mode SOQL/DML (`WITH USER_MODE` / `AccessLevel.USER_MODE`) except tightly scoped system audit logging.
- **Custom Metadata Caching:** Use `CustomMetadataType__mdt.getAll().values()` so reading rules consumes zero SOQL queries.
- **Meaningful Unit Testing:** Target **≥85% code coverage** with assertions covering positive, negative, bulk (200+ records), sharing/FLS, and HTTP mock failures.

---

## 2. Complete Apex Class Inventory

### 2.1 Required Core Classes (13)

| Class Name | Type | Sharing | Primary Responsibility |
| :--- | :--- | :--- | :--- |
| `LeadController` | Controller | `with sharing` | Thin `@AuraEnabled` endpoints for `leadManagement`, `leadDetailWorkspace`, `leadScoreCard`: search/paginate leads, fetch lead detail + insights, trigger manual rescore, log interaction, approve/reject insight. |
| `LeadScoringService` | Service | `with sharing` | Loads `Lead_Scoring_Rule__mdt`, computes deterministic `0–100` score (Budget 30, Interest 30, Timeline 20, Engagement 20), assigns `Lead_Classification__c`, builds `Score_Explanation__c` & `Priority_Recommendation__c`, creates `Lead_Insight__c` snapshots. **Scoring rules:** evaluate each category independently; sort active rules by `Sort_Order__c ASC`, tie-break by `DeveloperName ASC`; apply **first matching rule only** per category (so `Engagement` evaluates `>=5` before `>=3` before `>=1`); `Unknown`/`None`/`0`/blank award `0` pts (classify as `Unscored` when all 3 qualitative inputs are `Unknown`/`None` and `Engagement_Count__c = 0`); cap each category at `Max_Category_Points__c` and clamp final score to `[0, 100]` (theoretical max = **100**, not sum of all metadata rows). |
| `LeadAssignmentService` | Service | `with sharing` | Loads `Lead_Assignment_Rule__mdt` sorted by `Priority__c`, matches Leads against region/industry/source/score criteria, resolves target Queue or active User, updates `OwnerId` in bulk. |
| `OpportunityController` | Controller | `with sharing` | Thin `@AuraEnabled` endpoints for `salesPipelineBoard` & `salesForecastDashboard`: list opportunities by stage, update stage (with validation), calculate/fetch deal health & risk summary. |
| `FollowUpService` | Service | `with sharing` | Reads `Follow_Up_Policy__mdt`, creates initial follow-up `Task` records, evaluates overdue tasks, flags `Is_Escalated__c`, and prepares escalation alerts for managers. |
| `SalesAnalyticsService` | Service | `with sharing` | Aggregate SOQL queries powering `salesPilotDashboard`, `campaignAnalytics`, `salesForecastDashboard`, and `teamPerformance`: KPI totals, conversion rates, pipeline/closed revenue, campaign ROI, rep quota attainment. |
| `AIAnalysisController` | Controller | `with sharing` | Thin `@AuraEnabled` entry point for `aiSalesAssistant`: validates request type & access, enforces rate limits via `AIUsageService`, delegates to `AIProviderFactory`, validates output via `AIResponseValidator`, persists approved drafts only on explicit user action. |
| `AIProvider` | Interface | — | Provider-independent contract: `AIAnalysisResult analyze(AIAnalysisRequest request);` |
| `AIResponseValidator` | Utility/Validator | `with sharing` | Strictly parses JSON, checks required schema keys, validates field types and max lengths, strips unsafe HTML/markup, and returns validated DTO or structured validation error. |
| `AIUsageService` | Service | `with sharing`* | Counts daily external AI calls for rate limiting and writes sanitized telemetry rows to `AI_Usage_Log__c` (*narrowly scoped system insert helper only for audit log). |
| `LeadTriggerHandler` | Trigger Handler | `with sharing` | Orchestrates `Lead` trigger lifecycle (`before insert`, `before update`, `after insert`, `after update`) with recursion guard (`Set<Id>`). Calls `LeadDuplicateService`, `LeadScoringService`, and `LeadAssignmentService`. |
| `SalesFollowUpBatch` | Batch Apex | `with sharing` | `Database.Batchable<SObject>` scanning overdue follow-up tasks and stalled Hot/Warm Leads (scope size 200), calling `FollowUpService` to flag escalations with partial DML error handling (`Database.update(..., false)`). |
| `SalesReminderScheduler` | Scheduled Apex | `with sharing` | `Schedulable` class scheduled daily to launch `SalesFollowUpBatch`. |

### 2.2 Justified Supporting Classes

| Class Name | Type | Responsibility |
| :--- | :--- | :--- |
| `LeadTrigger` | Trigger | Single thin trigger on `Lead` delegating immediately to `LeadTriggerHandler`. |
| `LeadDuplicateService` | Service | Bulk-safe duplicate detection by normalized email and `Company + Phone`; sets `Duplicate_Flag__c`. |
| `OpportunityTrigger` / `OpportunityTriggerHandler` | Trigger + Handler | Thin trigger keeping `Deal_Health__c`, `Deal_Health_Score__c`, and `Last_Activity_Date__c` synchronized on stage/date changes. |
| `SalesInteractionTrigger` / `SalesInteractionTriggerHandler` | Trigger + Handler | Increments/recalculates `Lead.Engagement_Count__c`, updates `Opportunity.Last_Activity_Date__c`, and triggers Lead re-scoring when interactions are logged. |
| `AIProviderFactory` | Factory | Reads active `AI_Configuration__mdt` and returns `GeminiAIProvider`, `CloudflareAIProvider`, or `RuleBasedFallbackProvider`. |
| `GeminiAIProvider` | Adapter | Implements `AIProvider` using Salesforce Named Credential for Google Gemini API. |
| `CloudflareAIProvider` | Adapter | Implements `AIProvider` using Salesforce Named Credential for Cloudflare Workers AI. |
| `RuleBasedFallbackProvider` | Adapter | Implements `AIProvider` using deterministic Salesforce-native logic whenever external AI is disabled or fails. |
| `AIAnalysisRequest` / `AIAnalysisResult` | DTOs | Strongly typed request/response wrappers with no PII fields. |

---

## 3. Trigger Execution Flow

### `LeadTrigger` → `LeadTriggerHandler`
- **Recursion Control:** Static `Set<Id> processedAfterIds` prevents infinite re-entry.
- **Before Insert:**
  1. `LeadDuplicateService.flagDuplicates(newList)`
  2. `LeadScoringService.scoreLeadsInMemory(newList)` (populates score, classification, explanation, recommendation with **zero extra DML**!)
- **Before Update:**
  1. Re-run `LeadDuplicateService.flagDuplicates` only if `Email`, `Company`, or `Phone` changed.
  2. Re-run `LeadScoringService.scoreLeadsInMemory` only if scoring input fields changed (`Budget_Fit__c`, `Customer_Interest__c`, `Purchase_Timeline__c`, `Engagement_Count__c`).
- **After Insert:**
  1. `LeadScoringService.createScoreSnapshots(newList)` (creates initial `Lead_Insight__c` snapshot rows).
  2. `LeadAssignmentService.assignLeads(newList)` (runs only for Leads not manually assigned to a specific non-default owner).
- **After Update:**
  1. Create a new `Lead_Insight__c` snapshot only when `Lead_Score__c` or `Lead_Classification__c` actually changed.

> **No Duplicate Automation Check:** Follow-up `Task` creation and notifications on `Lead` are owned by **Flows** (see `flow-design.md`), NOT `LeadTriggerHandler`.

---

## 4. Async Apex Design

### `SalesFollowUpBatch`
- **QueryLocator:** Queries open `Task` records where `ActivityDate < TODAY` and `WhoId` refers to an unconverted `Lead` with `Is_Escalated__c = false`, plus stalled `Hot` Leads past SLA.
- **Execute (`scope` = 200):** Calls `FollowUpService.processOverdueItems(scope)` using bulk maps and `Database.update(..., false)`.
- **Finish:** Logs summary count (processed, escalated, failed) without exposing PII.

### `SalesReminderScheduler`
- **Cron Schedule (example):** `0 0 8 * * ?` (daily at 8:00 AM org time).
- Checks for an existing running instance of `SalesFollowUpBatch` via `AsyncApexJob` before executing `Database.executeBatch(new SalesFollowUpBatch(), 200)`.

---

## 5. Testing Strategy (Target ≥85% Coverage)

| Test Class | Key Test Scenarios |
| :--- | :--- |
| `TestDataFactory` | Reusable builders for Users (Admin/Mgr/Rep), Leads, Campaigns, Opportunities, Interactions, Targets. |
| `LeadScoringServiceTest` | Hot/Warm/Cold/Unscored boundaries, score explanation accuracy, bulk 200 Leads, custom metadata cap enforcement. |
| `LeadAssignmentServiceTest` | Priority rule ordering, wildcard matching, Queue assignment, fallback when no rule matches, bulk 200 Leads. |
| `LeadDuplicateServiceTest` | Exact email match (case-insensitive), company+phone match, non-duplicate passes, bulk mixed batch. |
| `LeadControllerTest` | Search/filter/pagination, manual rescore, insight approval/rejection, unauthorized FLS/CRUD checks via `System.runAs`. |
| `OpportunityControllerTest` | Stage updates, Closed Lost without Loss Reason error, Deal Health calculation, bulk updates. |
| `FollowUpServiceTest` | SLA policy calculation, overdue detection, escalation flagging, partial DML failures. |
| `SalesFollowUpBatchTest` | `Test.startTest()`/`Test.stopTest()` batch execution + `SalesReminderScheduler` cron scheduling. |
| `SalesAnalyticsServiceTest` | KPI counts, conversion % (including zero-lead division guard), campaign ROI, rep quota attainment. |
| `AIAnalysisControllerTest` | Uses `AIHttpCalloutMock` for: 200 valid JSON, 200 malformed JSON, 429 rate limit, 500 server error, timeout exception, disabled config, PII stripping verification, and `AI_Usage_Log__c` insertion. |
| `AIResponseValidatorTest` | Missing required keys, wrong types, oversized text truncation, HTML/script tag sanitization. |
