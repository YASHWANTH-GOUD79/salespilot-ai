# SalesPilot AI — Entity-Relationship (ER) Diagram

**Document Version:** 1.0  
**Phase:** Phase 3 — Architecture and Database Design

---

## 1. Object Inventory Summary

- **Standard Objects Reused (8):** `Lead`, `Account`, `Contact`, `Opportunity`, `Campaign`, `Task`, `Event`, `User`
- **Custom Objects Created (4):** `Lead_Insight__c`, `Sales_Interaction__c`, `Sales_Target__c`, `AI_Usage_Log__c`
- **Custom Metadata Types (4):** `Lead_Scoring_Rule__mdt`, `Lead_Assignment_Rule__mdt`, `AI_Configuration__mdt`, `Follow_Up_Policy__mdt`

---

## 2. Core CRM & Custom Object ER Diagram

```mermaid
erDiagram
    USER {
        Id Id PK
        String Username
        String Email
        Id ManagerId FK
        Boolean IsActive
    }

    CAMPAIGN {
        Id Id PK
        String Name
        String Status
        String Channel__c
        Number Target_Leads__c
        Currency ActualCost
        Currency BudgetedCost
    }

    LEAD {
        Id Id PK
        String FirstName
        String LastName
        String Company
        String Email
        String Status
        String LeadSource
        Id OwnerId FK
        Id Primary_Campaign__c FK
        Number Lead_Score__c
        String Lead_Classification__c
        String Budget_Fit__c
        String Customer_Interest__c
        String Purchase_Timeline__c
        Number Engagement_Count__c
        Date Next_Follow_Up_Date__c
        Boolean Duplicate_Flag__c
        Boolean Is_Escalated__c
    }

    ACCOUNT {
        Id Id PK
        String Name
        String Industry
        Id OwnerId FK
    }

    CONTACT {
        Id Id PK
        String FirstName
        String LastName
        String Email
        Id AccountId FK
        Id OwnerId FK
    }

    OPPORTUNITY {
        Id Id PK
        String Name
        Id AccountId FK
        Id OwnerId FK
        Id CampaignId FK
        String StageName
        Currency Amount
        Date CloseDate
        String Deal_Health__c
        Number Deal_Health_Score__c
        Number Originating_Lead_Score__c
        String Loss_Reason__c
    }

    TASK {
        Id Id PK
        String Subject
        String Status
        String Priority
        Date ActivityDate
        Id WhoId FK
        Id WhatId FK
        Id OwnerId FK
    }

    EVENT {
        Id Id PK
        String Subject
        DateTime StartDateTime
        DateTime EndDateTime
        Id WhoId FK
        Id WhatId FK
        Id OwnerId FK
    }

    LEAD_INSIGHT__C {
        Id Id PK
        String Name
        Id Lead__c FK
        Id Opportunity__c FK
        String Insight_Type__c
        Number Score_Snapshot__c
        String Summary__c
        String Recommended_Action__c
        String Draft_Content__c
        String Approval_Status__c
        Id Approved_By__c FK
        String Source__c
    }

    SALES_INTERACTION__C {
        Id Id PK
        String Name
        Id Lead__c FK
        Id Account__c FK
        Id Contact__c FK
        Id Opportunity__c FK
        Id OwnerId FK
        String Interaction_Type__c
        DateTime Interaction_Date__c
        String Outcome__c
        String Sentiment__c
    }

    SALES_TARGET__C {
        Id Id PK
        String Name
        Id Sales_Rep__c FK
        String Period_Type__c
        Date Period_Start_Date__c
        Date Period_End_Date__c
        Currency Target_Revenue__c
        Number Target_Qualified_Leads__c
        Percent Target_Conversion_Rate__c
        String Status__c
    }

    AI_USAGE_LOG__C {
        Id Id PK
        String Name
        Id Requested_By__c FK
        String Provider_Name__c
        String Feature_Name__c
        String Request_Status__c
        Number Http_Status_Code__c
        Number Latency_Ms__c
        Number Tokens_Used__c
        Boolean Fallback_Used__c
        String Related_Object_Type__c
        String Correlation_Id__c
    }

    USER ||--o{ LEAD : "owns (OwnerId)"
    USER ||--o{ ACCOUNT : "owns (OwnerId)"
    USER ||--o{ CONTACT : "owns (OwnerId)"
    USER ||--o{ OPPORTUNITY : "owns (OwnerId)"
    USER ||--o{ TASK : "assigned (OwnerId)"
    USER ||--o{ EVENT : "assigned (OwnerId)"
    USER ||--o{ SALES_TARGET__C : "assigned quota (Sales_Rep__c)"
    USER ||--o{ AI_USAGE_LOG__C : "triggers (Requested_By__c)"
    USER ||--o{ LEAD_INSIGHT__C : "approves (Approved_By__c)"
    USER ||--o{ USER : "manages (ManagerId)"

    CAMPAIGN ||--o{ LEAD : "sources (Primary_Campaign__c)"
    CAMPAIGN ||--o{ OPPORTUNITY : "influences (CampaignId)"

    ACCOUNT ||--o{ CONTACT : "has (AccountId)"
    ACCOUNT ||--o{ OPPORTUNITY : "has (AccountId)"
    ACCOUNT ||--o{ SALES_INTERACTION__C : "logs (Account__c)"

    LEAD ||--o{ LEAD_INSIGHT__C : "generates (Lead__c)"
    LEAD ||--o{ SALES_INTERACTION__C : "tracks (Lead__c)"
    LEAD ||--o{ TASK : "tracks (WhoId)"
    LEAD ||--o{ EVENT : "schedules (WhoId)"
    LEAD ||--o| ACCOUNT : "converts to"
    LEAD ||--o| CONTACT : "converts to"
    LEAD ||--o| OPPORTUNITY : "converts to"

    CONTACT ||--o{ SALES_INTERACTION__C : "participates (Contact__c)"
    OPPORTUNITY ||--o{ LEAD_INSIGHT__C : "analyzes (Opportunity__c)"
    OPPORTUNITY ||--o{ SALES_INTERACTION__C : "tracks (Opportunity__c)"
    OPPORTUNITY ||--o{ TASK : "tracks (WhatId)"
    OPPORTUNITY ||--o{ EVENT : "schedules (WhatId)"
```

---

## 3. Configuration Metadata (Custom Metadata Types)

Custom Metadata Types are platform configuration tables (read via `getAll()` in Apex with zero SOQL cost). They do **not** have FK joins to transactional records, so they are depicted separately for clarity.

```mermaid
flowchart LR
    LSR["Lead_Scoring_Rule__mdt<br/>(Category, Criteria, Weight_Points__c, Is_Active__c)"] -->|"Configures"| LSS["LeadScoringService"]
    LAR["Lead_Assignment_Rule__mdt<br/>(Region, Industry, Source, Min_Score, Owner, Priority)"] -->|"Configures"| LAS["LeadAssignmentService"]
    FUP["Follow_Up_Policy__mdt<br/>(Classification, SLA_Hours, Escalation_Hours, Priority)"] -->|"Configures"| FUS["FollowUpService"]
    AIC["AI_Configuration__mdt<br/>(Provider, Named_Credential, Model, Timeout, Rate_Limit)"] -->|"Configures"| APF["AIProviderFactory"]
```

---

## 4. Relationship Cardinality Summary

| Parent Object | Child Object | Relationship Type | Field API Name | Cardinality | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `Campaign` | `Lead` | Lookup | `Lead.Primary_Campaign__c` | 1 : 0..N | Optional attribution; standard `CampaignMember` also supported. |
| `Lead` | `Lead_Insight__c` | Lookup | `Lead_Insight__c.Lead__c` | 1 : 0..N | Lookup (not Master-Detail) so insights survive Lead conversion and can also attach to Opportunity. |
| `Opportunity` | `Lead_Insight__c` | Lookup | `Lead_Insight__c.Opportunity__c` | 1 : 0..N | Stores Opportunity risk summaries & AI next actions. |
| `User` | `Lead_Insight__c` | Lookup | `Lead_Insight__c.Approved_By__c` | 1 : 0..N | Tracks human approval actor. |
| `Lead` | `Sales_Interaction__c` | Lookup | `Sales_Interaction__c.Lead__c` | 1 : 0..N | Drives Lead engagement score & AI context. |
| `Account` | `Sales_Interaction__c` | Lookup | `Sales_Interaction__c.Account__c` | 1 : 0..N | Account-level touchpoints. |
| `Contact` | `Sales_Interaction__c` | Lookup | `Sales_Interaction__c.Contact__c` | 1 : 0..N | Contact-level touchpoints. |
| `Opportunity` | `Sales_Interaction__c` | Lookup | `Sales_Interaction__c.Opportunity__c` | 1 : 0..N | Drives Opportunity `Last_Activity_Date__c` & deal health. |
| `User` | `Sales_Target__c` | Lookup | `Sales_Target__c.Sales_Rep__c` | 1 : 0..N | Quota assigned to a Sales Representative. |
| `User` | `AI_Usage_Log__c` | Lookup | `AI_Usage_Log__c.Requested_By__c` | 1 : 0..N | Audit actor for AI request. |

> **Why Lookup instead of Master-Detail on `Lead_Insight__c` and `Sales_Interaction__c`?**
> Both objects may be linked to `Lead` *before* conversion and to `Account`/`Contact`/`Opportunity` *after* conversion. Using Lookup relationships prevents cascading deletes during cleanup/conversion and enables independent sharing controls.
