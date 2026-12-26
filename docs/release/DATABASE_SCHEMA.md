# SalesPilot AI — Database Schema (v1.0)

## Custom Objects (All `Private` OWD)

| Object API Name | Purpose | Key Relationships |
|---|---|---|
| `Lead_Insight__c` | Stores deterministic Lead Score Snapshots and AI insight records with approval status | Lookup to `Lead` |
| `Sales_Interaction__c` | Logs calls, emails, meetings, demos, sentiment, outcome, and objections | Lookups to `Lead` and `Opportunity` |
| `Sales_Target__c` | Stores periodic revenue targets by sales representative and region | Lookup to `User` (`Sales_Rep__c`, `SetNull` + VR) |
| `AI_Usage_Log__c` | Non-PII telemetry log for AI calls (provider, feature, status, HTTP code, latency, tokens, error/model alias, correlation ID) | Lookup to `User` (`Requested_By__c`, `SetNull` + VR) |

## Standard Object Extensions

- **Lead:** 14 custom fields covering `Region__c`, `Budget_Fit__c`, `Customer_Interest__c`, `Purchase_Timeline__c`, `Engagement_Count__c`, `Lead_Score__c`, `Lead_Classification__c`, `Score_Explanation__c`, `Priority_Recommendation__c`, `Is_Escalated__c`, duplicate tracking, etc. + 2 validation rules.
- **Opportunity:** 6 custom fields (`Deal_Health__c`, `Deal_Health_Score__c`, `Risk_Summary__c`, `Loss_Reason__c`, `Originating_Lead_Score__c`, `Last_Activity_Date__c`) + 2 validation rules (`Require_Loss_Reason_On_Closed_Lost`, `Deal_Health_Score_Range`).
- **Campaign:** 3 custom extension fields.
- **Activity (`Task`):** 3 DateTime fields for exact hourly follow-up tracking (`Follow_Up_Due_At__c`, `Escalation_At__c`, `Last_Reminder_DateTime__c`).

## Custom Metadata Types (19 Records)

| CMDT API Name | Records | Purpose |
|---|---|---|
| `Lead_Scoring_Rule__mdt` | 13 | Deterministic category scoring (max theoretical score = `100`) |
| `Lead_Assignment_Rule__mdt` | 1 (`Hot_Lead_Template`, inactive) | Configurable region/priority lead routing |
| `Follow_Up_Policy__mdt` | 3 (`Hot_Policy`, `Warm_Policy`, `Cold_Policy`) | Exact due, reminder, and escalation hour policies |
| `AI_Configuration__mdt` | 2 (`Default_AI_Config`, `NVIDIA_Nemotron_Config` — both `Is_Enabled__c = false`) | Provider, Named Credential, model, timeout, retries (`0`), daily cap (`40`) |

## Key Picklist Notes

- `AI_Usage_Log__c.Feature_Name__c` (restricted): `Lead Analysis`, `Customer Summary`, `Email Draft`, `Next Action`, `Objection Analysis`, `Opportunity Risk`, `Performance Summary`.
- `SalesPilotAIUsageService.sanitizeFeature()` maps LWC labels cleanly (`Follow-Up Guidance` → `Next Action`, `Analytics Summary` → `Performance Summary`, `General Sales` → `Customer Summary`).
