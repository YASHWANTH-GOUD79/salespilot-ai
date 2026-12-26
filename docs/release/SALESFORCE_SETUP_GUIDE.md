# SalesPilot AI — Salesforce Setup Guide (v1.0)

## Prerequisites

- Salesforce Developer Edition (or Sandbox/Enterprise org) supporting **API v68.0**.
- Salesforce CLI (`sf`) installed (`C:\Program Files\sf\bin\sf.cmd`).
- Git installed for version control.

## Step 1: Authenticate Org

```powershell
& "C:\Program Files\sf\bin\sf.cmd" org login web --alias SalesPilotOrg --instance-url https://login.salesforce.com --set-default
```

## Step 2: Deploy Metadata

Follow [DEPLOYMENT_GUIDE.md](DEPLOYMENT_GUIDE.md) to run dry-run validation and deploy `force-app/`.

## Step 3: Assign Permission Sets

Assign the minimum required permission set per user role:
- **`SalesPilot_Admin`:** Full SalesPilot object/field access, AI usage log management, all 6 app workspace tabs.
- **`SalesPilot_Manager`:** Team-level CRM operations (no `View All` / `Modify All` / `Delete`), all 6 app workspace tabs.
- **`SalesPilot_Rep`:** Standard rep CRM access, all 6 app workspace tabs (excludes `AI_Usage_Log__c` tab).

## Step 4: Verify Navigation

Open **App Launcher → SalesPilot AI**. Confirm all workspace tabs appear:
- Home
- SalesPilot Dashboard (`SalesPilot_Dashboard`)
- Leads Workspace (`SalesPilot_Leads`)
- Opportunity Pipeline (`SalesPilot_Opportunities`)
- Follow-Up Manager (`SalesPilot_FollowUps`)
- Team Performance (`SalesPilot_Reps`)
- AI Assistant (`SalesPilot_AI_Assistant`)

## Step 5: Optional Scheduled Follow-Up Job

`SalesReminderScheduler` is **not** automatically scheduled on deployment. To schedule manually via Developer Console / Anonymous Apex:

```apex
System.schedule('SalesPilot Follow-Up Hourly', '0 0 * * * ?', new SalesReminderScheduler(100));
```

## Step 6: Optional Record Page Placement

Add `SalesPilot AI Assistant` (`salesPilotAIAssistant`) to your **Lead** and **Opportunity** Lightning Record Pages in Lightning App Builder so users can query `LEAD_CONTEXT` and `OPPORTUNITY_CONTEXT` directly from records.
