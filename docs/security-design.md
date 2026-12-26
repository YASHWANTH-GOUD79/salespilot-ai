# SalesPilot AI — Security & Privacy Design

**Document Version:** 1.0  
**Phase:** Phase 3 — Architecture and Database Design

---

## 1. Security Model Overview

SalesPilot AI applies **least-privilege, defense-in-depth** security across every Salesforce layer:
1. **Organization-Wide Defaults (OWD) & Role Hierarchy**
2. **Permission Sets** (3 core roles)
3. **Object-Level Permissions (CRUD)**
4. **Field-Level Security (FLS)**
5. **Apex Security (`with sharing`, user-mode SOQL/DML)**
6. **External Integration Security (Named Credentials, no secrets in code)**
7. **AI Data Privacy & Governance**

---

## 2. Permission Sets

| Permission Set API Name | Label | Assigned To |
| :--- | :--- | :--- |
| `SalesPilot_Admin` | SalesPilot Administrator | System owner, Salesforce Admin |
| `SalesPilot_Manager` | SalesPilot Manager | Sales Managers / Team Leads |
| `SalesPilot_Rep` | SalesPilot Representative | Account Executives / SDRs / Sales Reps |

---

## 3. Object-Level Permissions (CRUD Matrix)

Legend: `C` = Create, `R` = Read, `E` = Edit, `D` = Delete, `VA` = View All, `MA` = Modify All, `—` = No Access.

| Object | `SalesPilot_Admin` | `SalesPilot_Manager` | `SalesPilot_Rep` |
| :--- | :--- | :--- | :--- |
| `Lead` | C, R, E, D, VA, MA | C, R, E | C, R, E |
| `Account` | C, R, E, D, VA, MA | C, R, E | C, R, E |
| `Contact` | C, R, E, D, VA, MA | C, R, E | C, R, E |
| `Opportunity` | C, R, E, D, VA, MA | C, R, E | C, R, E |
| `Campaign` | C, R, E, D, VA, MA | C, R, E | R |
| `Task` / `Event` | Standard full | Standard team | Standard own |
| `Lead_Insight__c` | C, R, E, D, VA, MA | C, R, E | C, R, E |
| `Sales_Interaction__c` | C, R, E, D, VA, MA | C, R, E | C, R, E |
| `Sales_Target__c` | C, R, E, D, VA, MA | C, R, E | R (own only via OWD) |
| `AI_Usage_Log__c` | C, R, E, D, VA, MA | R (own/subordinate via Role Hierarchy) | — (no direct read; service logs via controlled context) |

**Custom Metadata Type Access:**
- `SalesPilot_Admin`: Read + Setup Edit
- `SalesPilot_Manager`: Read (for transparency of rules)
- `SalesPilot_Rep`: No direct Setup visibility (Apex reads rules server-side using `getAll()`).

**Apex Class Access:**
- `SalesPilot_Admin`: All controllers & services
- `SalesPilot_Manager`: `LeadController`, `OpportunityController`, `AIAnalysisController`, `SalesAnalyticsService`
- `SalesPilot_Rep`: `LeadController`, `OpportunityController`, `AIAnalysisController`, `SalesAnalyticsService` (scoped strictly to accessible records via `with sharing` and `WITH USER_MODE`).

---

## 4. Field-Level Security Highlights
- System-computed fields (`Lead_Score__c`, `Lead_Classification__c`, `Score_Explanation__c`, `Last_Scored_Date__c`, `Engagement_Count__c`, `Duplicate_Flag__c`, `Deal_Health__c`, `Deal_Health_Score__c`, `Originating_Lead_Score__c`) are **Read-Only** for Managers and Reps in the UI so users cannot tamper with scoring integrity; only the system/Admin updates them.
- `AI_Usage_Log__c` fields are hidden from Sales Representatives.
- `Sales_Target__c` quota fields are **Read-Only** for Sales Representatives.

---

## 5. Record-Level Sharing Design

| Object | Recommended OWD | Access Expansion Mechanism |
| :--- | :--- | :--- |
| `Lead` | `Private` *(Org currently `ReadWriteTransfer` — pending separate OWD approval)* | Role Hierarchy (Managers see subordinate reps' leads) + Queue membership for unassigned leads. |
| `Account` / `Contact` | `Private` *(Org currently `ReadWrite` — pending separate OWD approval)* | Role Hierarchy + standard Account sharing. |
| `Opportunity` | `Private` *(Org currently `ReadWrite` — pending separate OWD approval)* | Role Hierarchy (no `View All` on `SalesPilot_Manager`). |
| `Lead_Insight__c` | `Private` *(Live)* | Role Hierarchy + record owner. |
| `Sales_Interaction__c` | `Private` *(Live)* | Role Hierarchy + record owner. |
| `Sales_Target__c` | `Private` *(Live)* | Role Hierarchy (Reps see only records where `OwnerId = UserInfo.getUserId()` or `Sales_Rep__c = UserInfo.getUserId()`). |
| `AI_Usage_Log__c` | `Private` *(Live)* | Admin `View All`; Managers read own/subordinate logs via Role Hierarchy; Reps have no object access. |

---

## 6. Apex Security Rules
1. Every controller and service class declares `with sharing` (no default/omitted sharing).
2. Use **`WITH USER_MODE`** on SOQL queries and **`AccessLevel.USER_MODE`** on DML whenever acting on behalf of an interactive user.
3. For narrow, strictly justified system operations (e.g., writing an audit row to `AI_Usage_Log__c` when a Rep runs AI analysis), encapsulate ONLY that single insert in a minimal helper with field validation—never expose generic `without sharing` query helpers to LWC.
4. Use bind variables for every dynamic input; never concatenate raw user input into SOQL/SOSL strings (prevents SOQL injection).
5. Escape/sanitize strings displayed in UI and never pass raw HTML from AI responses to DOM rendering (`lwc:dom="manual"` is forbidden for AI output).

---

## 7. AI Data Privacy & Credential Protection
- **Zero Hardcoded Secrets:** API keys, bearer tokens, and endpoint URLs live strictly inside **Salesforce Named Credentials / External Credentials** (never in Apex, LWC, Custom Metadata, or Git).
- **Data Minimization:** Before sending any prompt to an external LLM:
  - Strip `Email`, `Phone`, `MobilePhone`, `Street`, `FirstName`, `LastName`, Salesforce Record `Id`, and API credentials.
  - Send only business context: `Industry`, `Company` size/type (genericized if needed), `Budget_Fit__c`, `Customer_Interest__c`, `Purchase_Timeline__c`, `Lead_Score__c`, `Lead_Classification__c`, and summarized non-PII objection/stage context.
- **No Sensitive Logging:** `AI_Usage_Log__c` records **metadata only** (provider, feature, status, HTTP code, latency, tokens, fallback flag, correlation ID)—never prompts, responses, emails, or customer names.
- **Human-in-the-Loop:** AI cannot send emails, close/advance Opportunities, change owners, or delete records autonomously. Every generated draft or recommendation requires explicit human approval (`Approval_Status__c = 'Approved'`).
- **Safe Error Messages:** UI displays generic actionable messages (e.g., *"AI service temporarily unavailable; native rule-based analysis was used."*). Never leak stack traces, endpoint URLs, or HTTP headers.
