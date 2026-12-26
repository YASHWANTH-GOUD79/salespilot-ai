# SalesPilot AI — Data Dictionary

**Document Version:** 1.0  
**Phase:** Phase 3 — Architecture and Database Design

---

## 1. Naming Conventions & Standards
- Custom Objects: `Pascal_Case__c`
- Custom Fields: `Pascal_Case__c`
- Custom Metadata Types: `Pascal_Case__mdt`
- All API names avoid Salesforce reserved words and duplicate definitions across objects.
- Field-Level Security (FLS) is managed exclusively through Permission Sets (`SalesPilot_Admin`, `SalesPilot_Manager`, `SalesPilot_Rep`).

---

## 2. Custom Fields on Standard Objects

### 2.1 `Lead` (Standard Object Extension)

| Field API Name | Label | Type | Req | Default | Description / Values | FLS (Admin / Mgr / Rep) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `Lead_Score__c` | Lead Score | Number(3,0) | No | `0` | Deterministic score `0–100`. | E / R / R |
| `Lead_Classification__c` | Lead Classification | Picklist | No | `Unscored` | Values: `Hot`, `Warm`, `Cold`, `Unscored`. | E / R / R |
| `Score_Explanation__c` | Score Explanation | LongTextArea(1000) | No | — | Human-readable scoring breakdown. | E / R / R |
| `Last_Scored_Date__c` | Last Scored Date | DateTime | No | — | Timestamp of last score calculation. | E / R / R |
| `Budget_Fit__c` | Budget Fit | Picklist | No | `Unknown` | Values: `High`, `Medium`, `Low`, `Unknown`. (Max 30 pts) | E / E / E |
| `Customer_Interest__c` | Customer Interest | Picklist | No | `None` | Values: `High`, `Medium`, `Low`, `None`. (Max 30 pts) | E / E / E |
| `Purchase_Timeline__c` | Purchase Timeline | Picklist | No | `Unknown` | Values: `Immediate`, `1-3 Months`, `3-6 Months`, `6+ Months`, `Unknown`. (Max 20 pts) | E / E / E |
| `Engagement_Count__c` | Engagement Count | Number(5,0) | No | `0` | Maintained by `Sales_Interaction__c` / `LeadScoringService`. (Max 20 pts) | E / R / R |
| `Primary_Campaign__c` | Primary Campaign | Lookup(`Campaign`) | No | — | Primary attribution campaign. | E / E / E |
| `Next_Follow_Up_Date__c` | Next Follow-Up Date | Date | No | — | Next scheduled follow-up due date. | E / E / E |
| `Priority_Recommendation__c` | Priority Recommendation | Text(255) | No | — | Suggested action based on classification. | E / R / R |
| `Duplicate_Flag__c` | Duplicate Flag | Checkbox | No | `false` | Set by `LeadDuplicateService` on match. | E / R / R |
| `Is_Escalated__c` | Is Escalated | Checkbox | No | `false` | Set by `SalesFollowUpBatch` on SLA breach. | E / E / R |
| `Region__c` | Region | Picklist | No | — | Routing region (`North`, `South`, `East`, `West`, `Global`). | E / E / E |

**Validation Rules on `Lead`:**
- `Lead_Score_Range`: `NOT(ISBLANK(Lead_Score__c)) && (Lead_Score__c < 0 || Lead_Score__c > 100)` → *"Lead Score must be between 0 and 100."*
- `Engagement_Count_NonNegative`: `Engagement_Count__c < 0` → *"Engagement Count cannot be negative."*

**Duplicate / Unique Constraints:**
- Standard Salesforce Duplicate Rule (`Standard_Lead_Duplicate_Rule`) + custom bulk Apex check in `LeadDuplicateService` (normalized lowercase `Email`, and `Company` + normalized `Phone`). Email is **not** forced globally Unique to allow legitimate re-engagement tracking while still warning users via `Duplicate_Flag__c`.

---

### 2.2 `Opportunity` (Standard Object Extension)

| Field API Name | Label | Type | Req | Default | Description / Values | FLS (Admin / Mgr / Rep) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `Deal_Health__c` | Deal Health | Picklist | No | `Healthy` | Values: `Healthy`, `At Risk`, `Critical`. | E / R / R |
| `Deal_Health_Score__c` | Deal Health Score | Number(3,0) | No | `100` | `0–100` computed health index. | E / R / R |
| `Risk_Summary__c` | Risk Summary | LongTextArea(1000) | No | — | Rule-based or approved AI risk summary. | E / E / R |
| `Last_Activity_Date__c` | Last Activity Date | Date | No | — | Latest interaction/task completion date. | E / R / R |
| `Loss_Reason__c` | Loss Reason | Picklist | Cond. | — | Values: `Price`, `Competitor`, `No Budget`, `Timing`, `No Response`, `Other`. | E / E / E |
| `Originating_Lead_Score__c` | Originating Lead Score | Number(3,0) | No | — | Copied from `Lead.Lead_Score__c` on conversion (Lead field mapping). | E / R / R |

**Validation Rules on `Opportunity`:**
- `Require_Loss_Reason_On_Closed_Lost`: `ISPICKVAL(StageName, 'Closed Lost') && ISBLANK(TEXT(Loss_Reason__c))` → *"Please select a Loss Reason when closing an Opportunity as Lost."*
- `Deal_Health_Score_Range`: `NOT(ISBLANK(Deal_Health_Score__c)) && (Deal_Health_Score__c < 0 || Deal_Health_Score__c > 100)` → *"Deal Health Score must be between 0 and 100."*

---

### 2.3 `Campaign` (Standard Object Extension)

| Field API Name | Label | Type | Req | Default | Description / Values | FLS (Admin / Mgr / Rep) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `Channel__c` | Channel | Picklist | No | — | Values: `Web`, `Email`, `Social`, `Paid Ads`, `Referral`, `Event`, `Partner`. | E / E / R |
| `Target_Leads__c` | Target Leads | Number(6,0) | No | — | Planned lead generation target. | E / E / R |
| `ROI_Notes__c` | ROI Notes | LongTextArea(500) | No | — | Qualitative performance commentary. | E / E / R |

---

## 3. Custom Objects

### 3.1 `Lead_Insight__c` (Lead & Opportunity Insights)
- **Label:** Lead Insight | **Plural:** Lead Insights | **Record Name:** AutoNumber `INS-{00000}`
- **OWD Sharing:** `Private` (with Sharing by Owner/Role Hierarchy)
- **Justification:** Standard objects do not provide versioned explainable score snapshots, AI drafts, or human approval audit trails.

| Field API Name | Label | Type | Req | Default | Description / Values | FLS (Admin / Mgr / Rep) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `Lead__c` | Lead | Lookup(`Lead`) | No | — | Related Lead (nullable if Opportunity insight). | E / E / E |
| `Opportunity__c` | Opportunity | Lookup(`Opportunity`) | No | — | Related Opportunity (nullable if Lead insight). | E / E / E |
| `Insight_Type__c` | Insight Type | Picklist | Yes | `Score Snapshot` | Values: `Score Snapshot`, `AI Lead Analysis`, `Customer Summary`, `Email Draft`, `Next Action`, `Objection Analysis`, `Opportunity Risk Summary`. | E / E / E |
| `Source__c` | Source | Picklist | Yes | `Rule Engine` | Values: `Rule Engine`, `External AI`, `Fallback Rule`. | E / R / R |
| `Score_Snapshot__c` | Score Snapshot | Number(3,0) | No | — | Score value at time of insight generation. | E / R / R |
| `Summary__c` | Summary | LongTextArea(2000) | No | — | Concise insight or analysis summary. | E / E / E |
| `Recommended_Action__c` | Recommended Action | LongTextArea(1000) | No | — | Actionable recommendation for the rep. | E / E / E |
| `Draft_Content__c` | Draft Content | LongTextArea(4000) | No | — | Generated follow-up email or message draft. | E / E / E |
| `Approval_Status__c` | Approval Status | Picklist | Yes | `Pending Review` | Values: `Pending Review`, `Approved`, `Rejected`, `Not Required`. | E / E / E |
| `Approved_By__c` | Approved By | Lookup(`User`) | No | — | User who approved/rejected the insight. | E / E / R |
| `Approved_Date__c` | Approved Date | DateTime | No | — | Timestamp of human approval decision. | E / E / R |

**Validation Rules:**
- `Require_Parent_Record`: `ISBLANK(Lead__c) && ISBLANK(Opportunity__c)` → *"A Lead Insight must be linked to a Lead or an Opportunity."*

---

### 3.2 `Sales_Interaction__c` (Customer Interactions)
- **Label:** Sales Interaction | **Plural:** Sales Interactions | **Record Name:** AutoNumber `INT-{00000}`
- **OWD Sharing:** `Private`
- **Justification:** Captures structured multi-channel customer touchpoints with outcome and sentiment that drive engagement scoring and AI context without overloading standard Task descriptions.

| Field API Name | Label | Type | Req | Default | Description / Values | FLS (Admin / Mgr / Rep) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `Lead__c` | Lead | Lookup(`Lead`) | No | — | Related Lead. | E / E / E |
| `Account__c` | Account | Lookup(`Account`) | No | — | Related Account. | E / E / E |
| `Contact__c` | Contact | Lookup(`Contact`) | No | — | Related Contact. | E / E / E |
| `Opportunity__c` | Opportunity | Lookup(`Opportunity`) | No | — | Related Opportunity. | E / E / E |
| `Interaction_Type__c` | Interaction Type | Picklist | Yes | `Call` | Values: `Call`, `Email`, `Meeting`, `Demo`, `Chat`, `Proposal Review`. | E / E / E |
| `Interaction_Date__c` | Interaction Date | DateTime | Yes | `NOW()` | When the interaction occurred. | E / E / E |
| `Outcome__c` | Outcome | Picklist | Yes | `Neutral` | Values: `Positive`, `Neutral`, `Objection Raised`, `No Response`, `Negative`. | E / E / E |
| `Sentiment__c` | Sentiment | Picklist | No | `Neutral` | Values: `Positive`, `Neutral`, `Negative`. | E / E / E |
| `Objection_Category__c` | Objection Category | Picklist | No | `None` | Values: `None`, `Price`, `Timing`, `Competitor`, `Authority`, `Need`. | E / E / E |
| `Notes__c` | Notes | LongTextArea(2000) | No | — | Summary of discussion (sanitized before any AI call). | E / E / E |

**Validation Rules:**
- `Require_Related_CRM_Record`: `ISBLANK(Lead__c) && ISBLANK(Account__c) && ISBLANK(Contact__c) && ISBLANK(Opportunity__c)` → *"Link the interaction to at least one Lead, Account, Contact, or Opportunity."*

---

### 3.3 `Sales_Target__c` (Sales Targets / Quotas)
- **Label:** Sales Target | **Plural:** Sales Targets | **Record Name:** AutoNumber `TGT-{0000}`
- **OWD Sharing:** `Private` (Reps read own target only; Managers/Admins manage team targets)
- **Justification:** Salesforce standard Forecasting is unavailable/limited in Developer Edition without extra setup; `Sales_Target__c` provides clean, reportable periodic quotas.

| Field API Name | Label | Type | Req | Default | Description / Values | FLS (Admin / Mgr / Rep) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `Sales_Rep__c` | Sales Rep | Lookup(`User`) | Cond.* | — | Target owner (`SetNull` + Validation Rule `Require_Sales_Rep` because Salesforce disallows `Restrict` on `User` lookups). | E / E / R |
| `Period_Type__c` | Period Type | Picklist | Yes | `Monthly` | Values: `Monthly`, `Quarterly`, `Annual`. | E / E / R |
| `Period_Start_Date__c` | Period Start Date | Date | Yes | — | Quota start date. | E / E / R |
| `Period_End_Date__c` | Period End Date | Date | Yes | — | Quota end date. | E / E / R |
| `Target_Revenue__c` | Target Revenue | Currency(16,2) | Yes | `0` | Closed-won revenue goal. | E / E / R |
| `Target_Qualified_Leads__c` | Target Qualified Leads | Number(6,0) | No | `0` | Qualified leads goal. | E / E / R |
| `Target_Conversion_Rate__c` | Target Conversion Rate | Percent(5,2) | No | `0` | Target lead-to-opportunity conversion %. | E / E / R |
| `Status__c` | Status | Picklist | Yes | `Active` | Values: `Draft`, `Active`, `Completed`, `Archived`. | E / E / R |
| `Target_Key__c` | Target Key | Text(100) Unique | Yes | — | Composite key (`UserId_PeriodType_YYYY-MM-DD`) to prevent duplicate targets. | E / E / R |

**Validation Rules:**
- `Valid_Period_Dates`: `Period_End_Date__c <= Period_Start_Date__c` → *"Period End Date must be after Period Start Date."*
- `Positive_Target_Revenue`: `Target_Revenue__c < 0` → *"Target Revenue cannot be negative."*

---

### 3.4 `AI_Usage_Log__c` (AI Governance & Telemetry)
- **Label:** AI Usage Log | **Plural:** AI Usage Logs | **Record Name:** AutoNumber `AIL-{000000}`
- **OWD Sharing:** `Private` (Admin only; Managers optional read-only aggregate view via analytics)
- **Justification:** Required for AI governance, rate-limit enforcement, latency monitoring, and proving fallback behavior without storing confidential CRM payloads or PII.

| Field API Name | Label | Type | Req | Default | Description / Values | FLS (Admin / Mgr / Rep) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `Requested_By__c` | Requested By | Lookup(`User`) | Cond.* | — | User triggering the request (`SetNull` + Validation Rule `Require_Requested_By` because Salesforce disallows `Restrict` on `User` lookups). | E / R / None |
| `Provider_Name__c` | Provider Name | Text(60) | Yes | — | e.g., `Gemini`, `Cloudflare`, `RuleFallback`. | E / R / None |
| `Feature_Name__c` | Feature Name | Picklist | Yes | — | Values: `Lead Analysis`, `Customer Summary`, `Email Draft`, `Next Action`, `Objection Analysis`, `Opportunity Risk`, `Performance Summary`. | E / R / None |
| `Request_Status__c` | Request Status | Picklist | Yes | — | Values: `Success`, `Fallback`, `Rate Limited`, `Validation Failed`, `Error`, `Disabled`. | E / R / None |
| `Http_Status_Code__c` | HTTP Status Code | Number(4,0) | No | — | HTTP status code returned by provider (if called). | E / R / None |
| `Latency_Ms__c` | Latency (ms) | Number(8,0) | No | — | Callout round-trip latency. | E / R / None |
| `Tokens_Used__c` | Tokens Used | Number(8,0) | No | `0` | Token count reported by provider (if available). | E / R / None |
| `Fallback_Used__c` | Fallback Used | Checkbox | No | `false` | `true` if native rule fallback served the response. | E / R / None |
| `Error_Code__c` | Error Code | Text(100) | No | — | Non-sensitive error category code (no raw payloads/PII). | E / R / None |
| `Related_Object_Type__c` | Related Object Type | Text(40) | No | — | `Lead`, `Opportunity`, or `Analytics`. | E / R / None |
| `Correlation_Id__c` | Correlation ID | Text(64) | No | — | Unique trace ID for troubleshooting. | E / R / None |

---

## 4. Custom Metadata Types (Configuration)

### 4.1 `Lead_Scoring_Rule__mdt`
| Field API Name | Label | Type | Req | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `Category__c` | Category | Picklist | Yes | `Budget Fit`, `Customer Interest`, `Purchase Timeline`, `Engagement`. |
| `Field_Value__c` | Field Value | Text(80) | Yes | Picklist match or threshold (e.g., `High`, `Immediate`, `>=5`). |
| `Points__c` | Points | Number(3,0) | Yes | Points awarded when matched (category maxima: 30 / 30 / 20 / 20 = 100). |
| `Max_Category_Points__c` | Max Category Points | Number(3,0) | Yes | Cap for the category. |
| `Sort_Order__c` | Sort Order | Number(3,0) | Yes | Deterministic evaluation order. |
| `Is_Active__c` | Is Active | Checkbox | Yes | Toggle rule without deleting metadata. |

### 4.2 `Lead_Assignment_Rule__mdt`
| Field API Name | Label | Type | Req | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `Priority__c` | Priority | Number(3,0) | Yes | Lower number evaluated first. |
| `Region__c` | Region | Text(50) | No | Match against `Lead.Region__c` (blank = wildcard). |
| `Industry__c` | Industry | Text(80) | No | Match against `Lead.Industry` (blank = wildcard). |
| `Lead_Source__c` | Lead Source | Text(80) | No | Match against `Lead.LeadSource` (blank = wildcard). |
| `Min_Score__c` | Minimum Score | Number(3,0) | No | Minimum `Lead_Score__c` threshold. |
| `Target_Type__c` | Target Type | Picklist | Yes | `User` or `Queue`. |
| `Target_Developer_Name__c` | Target Developer Name | Text(80) | Yes | Queue API name or User alias/username reference. |
| `Is_Active__c` | Is Active | Checkbox | Yes | Enable/disable routing rule. |

### 4.3 `AI_Configuration__mdt`
| Field API Name | Label | Type | Req | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `Provider_Name__c` | Provider Name | Picklist | Yes | `Gemini`, `Cloudflare`, `RuleFallback`. |
| `Named_Credential__c` | Named Credential | Text(80) | No | Salesforce Named Credential DeveloperName (never store keys here). |
| `Model_Name__c` | Model Name | Text(100) | No | e.g., `gemini-2.0-flash`. |
| `Endpoint_Path__c` | Endpoint Path | Text(255) | No | Relative API path appended to `callout:<NC>`. |
| `Timeout_Ms__c` | Timeout (ms) | Number(6,0) | Yes | Default `10000` (max `60000`). |
| `Max_Retries__c` | Max Retries | Number(2,0) | Yes | Default `1` (only for transient 502/503/504). |
| `Daily_Rate_Limit__c` | Daily Rate Limit | Number(6,0) | Yes | Org-wide max daily external AI calls. |
| `Is_Enabled__c` | Is Enabled | Checkbox | Yes | Master switch for external AI calls. |
| `Fallback_Enabled__c` | Fallback Enabled | Checkbox | Yes | Always `true` in production. |

### 4.4 `Follow_Up_Policy__mdt`
| Field API Name | Label | Type | Req | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `Lead_Classification__c` | Lead Classification | Picklist | Yes | `Hot`, `Warm`, `Cold`. |
| `Initial_Due_Hours__c` | Initial Due Hours | Number(4,0) | Yes | SLA for first follow-up (e.g., Hot: `4`, Warm: `24`, Cold: `72`). |
| `Reminder_Interval_Hours__c` | Reminder Interval Hours | Number(4,0) | Yes | Interval before overdue reminder. |
| `Escalation_Hours__c` | Escalation Hours | Number(4,0) | Yes | Hours overdue before manager escalation (e.g., Hot: `24`, Warm: `72`). |
| `Default_Task_Priority__c` | Default Task Priority | Picklist | Yes | `High`, `Normal`, `Low`. |
| `Is_Active__c` | Is Active | Checkbox | Yes | Toggle policy. |

---

## 5. Planned Formula / Roll-Up Fields
- Keep roll-up/computed fields lightweight because `Lead_Insight__c` and `Sales_Interaction__c` use Lookup relationships (standard Salesforce Roll-Up Summary fields require Master-Detail).
- `Lead.Engagement_Count__c` and `Opportunity.Last_Activity_Date__c` are maintained in bulk-safe Apex (`LeadScoringService` / `OpportunityTriggerHandler`) via aggregate SOQL.
- Suggested formula on `Lead_Insight__c`: none required initially; UI renders relative badges cleanly from `Approval_Status__c` and `Source__c`.
