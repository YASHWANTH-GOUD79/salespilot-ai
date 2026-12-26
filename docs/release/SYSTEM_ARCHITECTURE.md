# SalesPilot AI — System Architecture (v1.0)

## High-Level Architecture

```mermaid
flowchart TD
    UI["48 Lightning Web Components (6 Workspaces)"] --> CTRL["@AuraEnabled Controllers (with sharing)"]
    CTRL --> SVC["Business Services (Scoring, Duplicate, Assignment, Health, Follow-Up, Analytics)"]
    TRIG["3 Thin Triggers (Lead, Opportunity, SalesInteraction)"] --> HAND["Trigger Handlers"]
    HAND --> SVC
    BATCH["SalesFollowUpBatch + SalesReminderScheduler"] --> SVC
    SVC --> DB["Salesforce CRM Database (Standard + Custom Objects + CMDTs)"]
    UI --> AICTRL["SalesPilotAIController"]
    AICTRL --> CTX["SalesPilotAIContextService (PII-Stripped, USER_MODE)"]
    AICTRL --> CFG["SalesPilotAIConfigurationService (CMDT)"]
    AICTRL --> USAGE["SalesPilotAIUsageService (Quota + Telemetry)"]
    AICTRL --> PROV["SalesPilotNvidiaAIProvider (Named Credential)"]
    PROV --> VAL["SalesPilotAIResponseValidator"]
    PROV --> EXT["NVIDIA Nemotron API (Disabled by Default)"]
```

## Layers

1. **Presentation Layer (48 LWCs / 6 FlexiPages):**
   - `salesPilotDashboard` (+ 7 child components)
   - `salesPilotLeadWorkspace` (+ 7 child components)
   - `salesPilotOpportunityWorkspace` (+ 7 child components)
   - `salesPilotFollowUpWorkspace` (+ 7 child components)
   - `salesPilotRepWorkspace` (+ 7 child components)
   - `salesPilotAIAssistant` (+ 7 child components)
2. **Controller Layer:** `LeadController`, `OpportunityController`, `FollowUpController`, `SalesPilotAIController`.
3. **Service Layer:** `LeadScoringService`, `LeadDuplicateService`, `LeadAssignmentService`, `OpportunityHealthService`, `FollowUpService`, `SalesAnalyticsService`, `SalesPilotAIConfigurationService`, `SalesPilotAIContextService`, `SalesPilotAIResponseValidator`, `SalesPilotAIUsageService`.
4. **Provider Layer:** `SalesPilotAIProvider` interface + `SalesPilotAIModels` DTOs + `SalesPilotNvidiaAIProvider`.
5. **Automation Layer:** `LeadTrigger`/`LeadTriggerHandler`, `OpportunityTrigger`/`OpportunityTriggerHandler`, `SalesInteractionTrigger`/`SalesInteractionTriggerHandler`, `SalesFollowUpBatch`, `SalesReminderScheduler`.
6. **Data & Metadata Layer:** Standard CRM objects (`Lead`, `Opportunity`, `Campaign`, `Task`/`Activity`), custom objects (`Lead_Insight__c`, `Sales_Interaction__c`, `Sales_Target__c`, `AI_Usage_Log__c`), and 4 Custom Metadata Types.

## Design Principles

- **Salesforce is the single source of truth.**
- **AI is strictly optional and disabled by default.**
- **One trigger per object**, thin triggers delegating to handlers and services.
- **Zero SOQL/DML inside loops**; bulk-safe for 200+ record transactions.
- **Strict security separation:** `with sharing` + `WITH USER_MODE` everywhere except two tightly scoped private nested helpers (`RollupExecutor` and `UsageLogger`).
