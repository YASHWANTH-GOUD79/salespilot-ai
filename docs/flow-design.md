# SalesPilot AI — Salesforce Flow Automation Design

**Document Version:** 1.0  
**Phase:** Phase 3 — Architecture and Database Design

---

## 1. Automation Governance Rule
To prevent conflicting updates, governor limit spikes, and duplicate notifications, **Apex and Flows have strictly separated responsibilities**:

| Responsibility | Owner |
| :--- | :--- |
| Duplicate detection, Lead scoring, Lead assignment, Engagement count rollup, Deal health scoring | **Apex Triggers / Services** |
| Email/Bell notifications, declarative follow-up task creation on Lead events, Closed-Won summary flag updates | **Salesforce Flows** |
| Daily org-wide overdue task scan & manager escalation | **`SalesFollowUpBatch` + `SalesReminderScheduler`** (with optional Flow notification triggered by `Is_Escalated__c` change so there is zero double escalation) |

---

## 2. Planned Salesforce Flows (6)

### Flow 1: `Lead_Creation_Notification`
- **Type:** Record-Triggered Flow (After Save — Create)
- **Object:** `Lead`
- **Entry Criteria:** `OwnerId` Is Null `False`
- **Actions:**
  1. Send Custom Notification (`New_Lead_Assigned`) to `Lead.OwnerId` (skip if owner is a Queue — send to Queue members or log only).
- **Fault Handling:** Fault path logs safe non-PII diagnostic alert or ends gracefully so Lead creation is never blocked by notification failure.

---

### Flow 2: `Lead_Follow_Up_Task_Creation`
- **Type:** Record-Triggered Flow (After Save — Create)
- **Object:** `Lead`
- **Entry Criteria:** `IsConverted = False` AND `Status != 'Unqualified'`
- **Actions:**
  1. Lookup matching active `Follow_Up_Policy__mdt` record by `Lead.Lead_Classification__c` (defaulting to `Warm` policy if `Unscored`).
  2. Calculate `ActivityDate` from `Initial_Due_Hours__c`.
  3. Create standard `Task`:
     - `WhoId = $Record.Id`
     - `OwnerId = $Record.OwnerId`
     - `Subject = "Initial Follow-Up: " + $Record.Company`
     - `Priority = Policy.Default_Task_Priority__c`
     - `Status = "Not Started"`
  4. Update `Lead.Next_Follow_Up_Date__c` if blank. *(Does not modify scoring fields to avoid re-triggering scoring logic.)*
- **Fault Handling:** Fault path captures DML failure without rolling back Lead insert unless critical.

---

### Flow 3: `High_Priority_Lead_Notification`
- **Type:** Record-Triggered Flow (After Save — Create or Update)
- **Object:** `Lead`
- **Entry Criteria:** `Lead_Classification__c = 'Hot'` AND (`ISNEW()` OR `Lead_Classification__c` Is Changed `True`)
- **Actions:**
  1. Send high-priority Custom Notification (`Hot_Lead_Alert`) to `Lead.OwnerId`.
  2. If `Lead.Owner.ManagerId` is populated, notify the Sales Manager as well.
  3. Avoid sending emails automatically to the customer.
- **Fault Handling:** Fault path prevents Lead save failures if Notification Type is missing in a sandbox.

---

### Flow 4: `Opportunity_Stage_Notification`
- **Type:** Record-Triggered Flow (After Save — Update)
- **Object:** `Opportunity`
- **Entry Criteria:** `StageName` Is Changed `True` AND `StageName != 'Closed Won'` *(Closed Won is handled exclusively by Flow 6 to prevent duplicate alerts).*
- **Actions:**
  1. Send Custom Notification (`Opportunity_Stage_Changed`) to `Opportunity.OwnerId` (and Manager if `StageName = 'Closed Lost'` or `Amount >= 50000`).
- **Fault Handling:** Fault path handles missing Manager or Notification Type safely.

---

### Flow 5: `Overdue_Follow_Up_Escalation`
- **Type:** Record-Triggered Flow (After Save — Update) *(Triggered cleanly by `SalesFollowUpBatch` setting `Lead.Is_Escalated__c = true` — **NO duplicate scheduled scan**!)*
- **Object:** `Lead`
- **Entry Criteria:** `Is_Escalated__c = True` AND `Is_Escalated__c` Is Changed `True`
- **Actions:**
  1. Fetch `Lead.Owner.ManagerId`.
  2. If Manager exists:
     - Send Custom Notification (`Lead_Escalated_Alert`) to Manager.
     - Create review `Task` for Manager: `"Escalated Lead Review: " + $Record.Company` (Priority: `High`, Due: `TODAY + 1`).
  3. If Manager is blank: notify designated Sales Admin / Queue fallback.
- **Fault Handling:** Fault path isolates notification errors per record.

> **Why this design?** Putting the heavy daily query inside `SalesFollowUpBatch` and keeping the notification/task side effect inside `Overdue_Follow_Up_Escalation` gives bulk scalability AND declarative admin customizability with **zero duplicate automation**.

---

### Flow 6: `Closed_Won_Reporting_Update`
- **Type:** Record-Triggered Flow (After Save — Update)
- **Object:** `Opportunity`
- **Entry Criteria:** `StageName = 'Closed Won'` AND `StageName` Is Changed `True`
- **Actions:**
  1. Set `Opportunity.Deal_Health__c = 'Healthy'`, `Deal_Health_Score__c = 100`, `Risk_Summary__c = 'Closed Won — no active deal risk.'`.
  2. Send celebratory Custom Notification (`Deal_Closed_Won`) to Owner and Manager.
- **Fault Handling:** Fault path logs safely without blocking Opportunity close.

---

## 3. Flow Best Practices Checklist
- [ ] All Record-Triggered Flows use **Entry Criteria** so they do not fire unnecessarily on every save.
- [ ] No DML or `Get Records` inside Flow Loops.
- [ ] No duplicate task creation or duplicate alert emails between Flows and Apex.
- [ ] Fault paths attached to every `Create Records`, `Update Records`, and `Action` element.
- [ ] Meaningful Flow API names and descriptions documented for deployment.
