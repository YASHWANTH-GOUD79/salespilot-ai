# SalesPilot AI — Security Guide (v1.0)

## Access Control & Sharing

- **Custom Objects (`Private` OWD):** `Lead_Insight__c`, `Sales_Interaction__c`, `Sales_Target__c`, `AI_Usage_Log__c`.
- **Standard Objects (Unchanged from Org Defaults):** `Lead` (`ReadWriteTransfer`), `Opportunity`/`Account`/`Contact` (`ReadWrite`), `Campaign` (`FullAccess`). Apex does **not** claim team-only visibility while standard objects use public internal sharing.
- **Permission Sets:**
  - `SalesPilot_Admin`: Administrative access including `AI_Usage_Log__c`.
  - `SalesPilot_Manager`: `viewAllRecords = false` across all managed objects (patched in Phase 4.2).
  - `SalesPilot_Rep`: Least-privilege rep access; no `AI_Usage_Log__c` object/tab access.

## Apex Security Model

- All controllers and services declare `with sharing` and use `WITH USER_MODE` / `AccessLevel.USER_MODE`.
- **Exactly two** narrowly scoped `private without sharing` nested helpers exist:
  1. `SalesInteractionTriggerHandler.RollupExecutor` — `COUNT`/`MAX` roll-ups + atomic `AccessLevel.SYSTEM_MODE` updates strictly for `Lead.Engagement_Count__c` and `Opportunity.Last_Activity_Date__c`.
  2. `SalesPilotAIUsageService.UsageLogger` — org-wide daily budget `COUNT()` and non-PII `AI_Usage_Log__c` insert.

## AI Privacy & Guardrails

- **PII Exclusion:** `SalesPilotAIContextService` strips Names, Emails, Phones, Company/Account names, Owner IDs, and Record IDs before serializing context (`MAX_CONTEXT_CHARS = 2400`).
- **Telemetry Only:** `AI_Usage_Log__c` stores metadata only (zero prompts, zero responses, zero API keys, zero PII).
- **Hidden Reasoning:** `reasoning_content` is checked internally for presence only; never exposed to users.
- **No Autonomous Actions:** AI output is advisory only and can never execute Salesforce DML, send emails, or update records.
- **Client-Side Safety:** Static scan confirmed zero `localStorage`, `sessionStorage`, `document.cookie`, `innerHTML`, or `eval()` across all 48 LWC bundles.
- **Secrets Scan:** Zero hardcoded API keys, Bearer tokens, or passwords across all 37 Apex classes.
