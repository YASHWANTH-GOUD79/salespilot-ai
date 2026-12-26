# SalesPilot AI — Implementation Roadmap

**Document Version:** 1.0  
**Phase:** Phase 3 — Architecture and Database Design

---

## 1. Sequential Phase Plan (Phase 4 Onwards)

| Phase | Name | Key Deliverables | Depends On |
| :--- | :--- | :--- | :--- |
| **Phase 4** | Salesforce Metadata Implementation | Custom fields on `Lead`, `Opportunity`, `Campaign`; 4 custom objects (`Lead_Insight__c`, `Sales_Interaction__c`, `Sales_Target__c`, `AI_Usage_Log__c`); 4 Custom Metadata Types + default records (scoring weights 30/30/20/20, assignment rules, follow-up policies, AI config); validation rules; duplicate rule; page layouts; custom tabs; `SalesPilot AI` Lightning App. | Phase 3 approval + authenticated Developer Edition org |
| **Phase 5** | Apex Business Logic | Core controllers, services, trigger handlers, triggers (`LeadTrigger`, `OpportunityTrigger`, `SalesInteractionTrigger`), `SalesFollowUpBatch`, `SalesReminderScheduler`, and DTOs. | Phase 4 metadata |
| **Phase 6** | Lightning Web Components | All 11 LWCs (`salesPilotDashboard`, `leadManagement`, `leadDetailWorkspace`, `leadScoreCard`, `aiSalesAssistant`, `leadInsightsPanel`, `salesPipelineBoard`, `followUpManager`, `campaignAnalytics`, `salesForecastDashboard`, `teamPerformance`) + Flexipages. | Phase 5 Apex controllers |
| **Phase 7** | Salesforce Flow Automation | 6 Flows (`Lead_Creation_Notification`, `Lead_Follow_Up_Task_Creation`, `High_Priority_Lead_Notification`, `Opportunity_Stage_Notification`, `Overdue_Follow_Up_Escalation`, `Closed_Won_Reporting_Update`) + Custom Notification Types. | Phase 4 metadata & Phase 5 trigger boundaries |
| **Phase 8** | AI Integration | `AIProvider`, `AIProviderFactory`, `GeminiAIProvider`, `CloudflareAIProvider`, `RuleBasedFallbackProvider`, `AIResponseValidator`, `AIUsageService`, prompt templates in `ai/`, Named Credential setup guide. | Phase 5 & Phase 6 (`aiSalesAssistant`) |
| **Phase 9** | Security Implementation | Permission Sets (`SalesPilot_Admin`, `SalesPilot_Manager`, `SalesPilot_Rep`), FLS, Apex class access, OWD & sharing verification, external credential principal assignment. | Phases 4–8 |
| **Phase 10** | Testing & Debugging | Complete Apex test suite (`TestDataFactory`, `AIHttpCalloutMock`, service/controller/trigger/batch/scheduler/validator tests), LWC Jest smoke tests where applicable, **≥85% Apex code coverage**, bug fixes. | Phases 5–9 |
| **Phase 11** | Reports & Dashboards | Standard/custom Report Types, Lead/Pipeline/Campaign/Rep Performance reports, Executive Dashboard inside Salesforce. | Phase 4 & sample demo data |
| **Phase 12** | Final Deployment & Verification | Clean full deploy to target Developer Edition org, end-to-end UAT across all 3 roles (Admin/Manager/Rep), verify AI fallback with provider disabled/failing, capture screenshots. | Phases 10–11 |
| **Phase 13** | Documentation & Skillwallet Submission | Final README, User Manual, Deployment Guide, Test Report (actual verified coverage), Demo Script, Screenshots, clean GitHub repo. | Phase 12 |

---

## 2. Dependency Flow

```mermaid
flowchart LR
    P4["Phase 4: Metadata"] --> P5["Phase 5: Apex Core"]
    P4 --> P7["Phase 7: Flows"]
    P5 --> P6["Phase 6: LWCs"]
    P5 --> P8["Phase 8: AI Layer"]
    P6 --> P8
    P6 --> P9["Phase 9: Security"]
    P7 --> P9
    P8 --> P9
    P9 --> P10["Phase 10: Testing"]
    P4 --> P11["Phase 11: Reports & Dashboards"]
    P10 --> P12["Phase 12: Final Deploy & UAT"]
    P11 --> P12
    P12 --> P13["Phase 13: Docs & Submission"]
```

---

## 3. Testing Milestones
- **Milestone 1 (End of Phase 5):** Unit tests for `LeadScoringService`, `LeadAssignmentService`, `LeadDuplicateService`, and `LeadTriggerHandler` pass with bulk 200-record tests.
- **Milestone 2 (End of Phase 8):** Mocked callout tests (`AIHttpCalloutMock`) prove valid JSON parsing, invalid JSON rejection, rate-limit handling, error fallback, and PII exclusion.
- **Milestone 3 (End of Phase 9):** `System.runAs` tests verify Admin, Manager, and Rep access boundaries.
- **Milestone 4 (End of Phase 10):** Full org test run achieves **≥85% code coverage** with zero failing tests.

---

## 4. Deployment Strategy
- Source-driven deployments via Salesforce CLI:
  - `sf project deploy start --dry-run` (validate before deploying)
  - `sf project deploy start --test-level RunLocalTests`
- Sample data scripts stored in `scripts/apex/` and `demo/` (never committed with real customer PII).
- Named Credential secrets configured manually in Salesforce Setup (never stored in repository metadata).
- Rollback strategy: Git tagged commits per completed phase; destructive changes require explicit user approval before execution.

---

## 5. Pre-Phase 4 Prerequisite
Before starting **Phase 4** deployment verification, you will need to authenticate a **Salesforce Developer Edition** org using:
```powershell
& "C:\Program Files\sf\bin\sf.cmd" org login web --alias SalesPilotDev --set-default
```
*(Metadata XML files can also be authored locally first and validated/deployed once the org is connected.)*
