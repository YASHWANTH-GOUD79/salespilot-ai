# SalesPilot AI — v1.0.0

**AI-Powered Sales & Lead Intelligence Management System (Salesforce-Native)**

SalesPilot AI is an enterprise-style, Salesforce-native CRM application designed for small and medium-sized businesses. It provides deterministic lead scoring, duplicate detection, configurable lead routing, opportunity deal health tracking, automated follow-up escalation, sales analytics, representative performance leaderboards, and a secure, opt-in NVIDIA Nemotron AI Sales Assistant.

> **Release Status:** **v1.0.0 — Ready for Portfolio & Core CRM Use**
> - **50/50** SalesPilot Apex tests passed (`100%`)
> - **86%** org-wide Apex code coverage (`80%–100%` across every SalesPilot class)
> - **7** unrelated pre-existing DreamHouse sample test failures in the dev org (not modified)
> - **External NVIDIA AI remains disabled by default** (`Is_Enabled__c = false`)
> - **Live NVIDIA verification inside Salesforce is pending manual External Credential setup**

---

## Key Features

| Module | Tab / Workspace | Capabilities |
|---|---|---|
| Executive Dashboard | `SalesPilot_Dashboard` | KPI cards, Lead/Opp/Follow-Up breakdowns, pipeline chart, date filters |
| Lead Management | `SalesPilot_Leads` | Search, filter, sort, CRUD, deterministic scoring (`0–100`), duplicate warnings, interaction timeline |
| Opportunity Pipeline | `SalesPilot_Opportunities` | Stage-grouped Kanban board, deal health scoring, validation-aware editing |
| Follow-Up Manager | `SalesPilot_FollowUps` | Priority-based follow-up Tasks (`Hot`/`Warm`/`Cold`), exact DateTime deadlines, escalation, rescheduling |
| Team Performance | `SalesPilot_Reps` | Representative leaderboard, conversion rates, pipeline & won revenue charts |
| AI Sales Assistant | `SalesPilot_AI_Assistant` | Grounded Q&A with PII-stripped context, Facts vs Recommendations separation, safe-disabled mode |

---

## Architecture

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

---

## Technology Stack

- **Platform:** Salesforce CRM (API v68.0, Salesforce DX)
- **Backend:** Apex (`with sharing`, `WITH USER_MODE`), SOQL, Batch Apex, Scheduled Apex, Triggers
- **Frontend:** 48 Lightning Web Components (SLDS) across 6 FlexiPages
- **Configuration:** Custom Metadata Types (`Lead_Scoring_Rule__mdt`, `Lead_Assignment_Rule__mdt`, `Follow_Up_Policy__mdt`, `AI_Configuration__mdt`)
- **AI Integration:** Provider-independent Apex adapter (`SalesPilotNvidiaAIProvider`) using modern Named/External Credentials (`SalesPilot_NVIDIA_API`, `SalesPilot_NVIDIA_Auth`) targeting `nvidia/nemotron-3.5-super-vl-120b-a12b`

---

## Salesforce Components

- **Apex Classes:** 37 (22 production + 15 test classes)
- **Apex Triggers:** 3 (`LeadTrigger`, `OpportunityTrigger`, `SalesInteractionTrigger`)
- **LWC Bundles:** 48 (6 workspaces × 8 components)
- **Custom Objects:** `Lead_Insight__c`, `Sales_Interaction__c`, `Sales_Target__c`, `AI_Usage_Log__c`
- **Standard Object Extensions:** `Lead`, `Opportunity`, `Campaign`, `Activity`
- **Permission Sets:** `SalesPilot_Admin`, `SalesPilot_Manager`, `SalesPilot_Rep`
- **Lightning App:** `SalesPilot_AI`

---

## AI Architecture

- **Provider-Independent Interface:** `SalesPilotAIProvider` + `SalesPilotAIModels` DTOs
- **Adapter:** `SalesPilotNvidiaAIProvider` (non-streaming, `enable_thinking: false`, `Max_Retries__c = 0`, zero paid fallback)
- **Context Security:** `SalesPilotAIContextService` enforces `WITH USER_MODE`, caps context at `2400` chars, and strips Names, Emails, Phones, Company/Account names, Owner IDs, and Record IDs
- **Response Validation:** `SalesPilotAIResponseValidator` preserves both requested and returned model IDs, extracts token usage, and keeps `reasoning_content` hidden internally
- **Quota & Telemetry:** `SalesPilotAIUsageService` enforces a `40` requests/day cap and logs non-PII metadata only to `AI_Usage_Log__c`

---

## Security Design

- All controllers/services use `with sharing` and `WITH USER_MODE`.
- Only **2** tightly scoped `private without sharing` nested helpers exist (`SalesInteractionTriggerHandler.RollupExecutor` and `SalesPilotAIUsageService.UsageLogger`).
- Custom objects use `Private` OWD; standard object OWDs remain unchanged from org defaults.
- Zero hardcoded API keys, tokens, or passwords; zero browser storage (`localStorage`/`sessionStorage`/`document.cookie`) or XSS sinks (`innerHTML`/`eval`).

---

## Installation & Configuration

1. Authenticate Salesforce CLI:
   ```powershell
   & "C:\Program Files\sf\bin\sf.cmd" org login web --alias SalesPilotOrg --instance-url https://login.salesforce.com --set-default
   ```
2. Validate and deploy (see [docs/release/DEPLOYMENT_GUIDE.md](docs/release/DEPLOYMENT_GUIDE.md)):
   ```powershell
   & "C:\Program Files\sf\bin\sf.cmd" project deploy start --dry-run --target-org SalesPilotOrg --source-dir force-app
   ```
3. Assign `SalesPilot_Admin`, `SalesPilot_Manager`, or `SalesPilot_Rep` and open **App Launcher → SalesPilot AI**.
4. *(Optional)* Configure the NVIDIA External Credential secret and `Authorization` header manually in Salesforce Setup per [docs/release/AI_CONFIGURATION_GUIDE.md](docs/release/AI_CONFIGURATION_GUIDE.md) before enabling `Is_Enabled__c = true`.

---

## Test Results

- **Full Org Run (`RunLocalTests`, Run ID `707fj00001XNet2`):**
  - **SalesPilot AI Tests:** **`50 / 50` Passed (`100%`)**
  - **Org-Wide Coverage:** **`86%`** (`80%–100%` per SalesPilot class)
  - **Pre-Existing Unrelated Failures:** `7` DreamHouse sample app tests (`FileUtilitiesTest`, `TestSampleDataController`, `TestPropertyController`) failing on `REQUIRED_FIELD_MISSING: [Street_Address__c]`
  - **Jest / ESLint:** Not run locally (`node_modules/` not installed)
  - **Live NVIDIA Callout:** Pending manual External Credential setup in Setup

See [docs/release/TESTING_REPORT.md](docs/release/TESTING_REPORT.md) for the complete breakdown.

---

## Screenshots

Screenshots are not yet captured in this repository. Recommended captures to add under `screenshots/` after deploying to your org:
- Executive Dashboard (`SalesPilot_Dashboard`)
- Lead Management Workspace (`SalesPilot_Leads`)
- Opportunity Pipeline Kanban (`SalesPilot_Opportunities`)
- Follow-Up Manager (`SalesPilot_FollowUps`)
- Team Performance Leaderboard (`SalesPilot_Reps`)
- AI Sales Assistant (`SalesPilot_AI_Assistant` — safe-disabled state)

---

## Known Limitations

- External NVIDIA AI requires manual Setup of the encrypted API key, `Authorization` header, and `SalesPilot_Admin` principal access.
- Standard object OWDs retain org defaults (`Lead`: `ReadWriteTransfer`; `Opportunity`/`Account`/`Contact`: `ReadWrite`).
- Minor TOCTOU burst window exists at the `39/40` daily AI quota boundary.
- Notification-delivery Flows for follow-up escalations/reminders are deferred beyond v1.0.
- Full list: [docs/release/KNOWN_LIMITATIONS.md](docs/release/KNOWN_LIMITATIONS.md).

---

## Future Improvements

- Automated notification Flows for `Lead.Is_Escalated__c` and hourly follow-up reminders.
- `@AuraEnabled` endpoint to display today's remaining AI request budget in `salesPilotAIStatus`.
- Local LWC Jest unit test suite and CI workflow (GitHub Actions + SF dry-run validation).
- Role-hierarchy sharing impact assessment and optional Private OWD rollout for `Lead`/`Opportunity`.

---

## Documentation Index

- [SYSTEM_ARCHITECTURE.md](docs/release/SYSTEM_ARCHITECTURE.md)
- [DATABASE_SCHEMA.md](docs/release/DATABASE_SCHEMA.md)
- [SALESFORCE_SETUP_GUIDE.md](docs/release/SALESFORCE_SETUP_GUIDE.md)
- [AI_CONFIGURATION_GUIDE.md](docs/release/AI_CONFIGURATION_GUIDE.md)
- [SECURITY_GUIDE.md](docs/release/SECURITY_GUIDE.md)
- [TESTING_REPORT.md](docs/release/TESTING_REPORT.md)
- [DEPLOYMENT_GUIDE.md](docs/release/DEPLOYMENT_GUIDE.md)
- [KNOWN_LIMITATIONS.md](docs/release/KNOWN_LIMITATIONS.md)
- [USER_GUIDE.md](docs/release/USER_GUIDE.md)
