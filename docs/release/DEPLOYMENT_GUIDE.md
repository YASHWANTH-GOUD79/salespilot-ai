# SalesPilot AI — Deployment Guide (v1.0)

## Environment

- **Org Alias:** `SalesPilotOrg` (API v68.0)
- **Project Root:** `C:\Users\yashw\.gemini\antigravity\scratch\salespilot-ai`
- **Salesforce CLI:** `C:\Program Files\sf\bin\sf.cmd` (`@salesforce/cli/2.159.7`)

## Dry-Run Validation & Deployment

```powershell
# 1. Validate (no org changes)
& "C:\Program Files\sf\bin\sf.cmd" project deploy start --dry-run --target-org SalesPilotOrg --source-dir force-app --test-level RunSpecifiedTests --tests LeadScoringServiceTest --tests LeadDuplicateServiceTest --tests LeadAssignmentServiceTest --tests LeadControllerTest --tests OpportunityHealthServiceTest --tests OpportunityControllerTest --tests FollowUpServiceTest --tests FollowUpControllerTest --tests SalesFollowUpBatchTest --tests SalesAnalyticsServiceTest --tests LeadTriggerHandlerTest --tests OpportunityTriggerHandlerTest --tests SalesInteractionTriggerTest --tests SalesPilotAIIntegrationTest --tests SalesPilotAIContextServiceTest

# 2. Deploy after validation succeeds
& "C:\Program Files\sf\bin\sf.cmd" project deploy start --target-org SalesPilotOrg --source-dir force-app --test-level RunSpecifiedTests --tests LeadScoringServiceTest --tests LeadDuplicateServiceTest --tests LeadAssignmentServiceTest --tests LeadControllerTest --tests OpportunityHealthServiceTest --tests OpportunityControllerTest --tests FollowUpServiceTest --tests FollowUpControllerTest --tests SalesFollowUpBatchTest --tests SalesAnalyticsServiceTest --tests LeadTriggerHandlerTest --tests OpportunityTriggerHandlerTest --tests SalesInteractionTriggerTest --tests SalesPilotAIIntegrationTest --tests SalesPilotAIContextServiceTest
```

## Key Production Deployment IDs (Release History)

| Stage | Description | Deploy ID |
|---|---|---|
| Phase 4 | Foundation metadata (137 components) | `0Affj00000eswpZCAQ` |
| Phase 4.2 | `SalesPilot_Manager` security patch | `0Affj00000esYKECA2` |
| Stage 5.1 | `LeadScoringService` | `0Affj00000eszDxCAI` |
| Stage 5.2 | Lead Management Engine | `0Affj00000et00MCAQ` |
| Stage 5.3 | Opportunity Management Engine | `0Affj00000et0l7CAA` |
| Stage 5.4.2 | Activity DateTime fields & Follow-Up Engine | `0Affj00000etG57CAE` / `0Affj00000et8yoCAA` |
| Stage 5.5 | `SalesAnalyticsService` | `0Affj00000etIrhCAE` |
| Stage 5.6.2 | Triggers & `RollupExecutor` security fix | `0Affj00000etYurCAE` |
| Stage 6.1 / 6.1.2 | Executive Dashboard & App/Tab visibility | `0Affj00000etbUXCAY` / `0Affj00000etfWXCAY` |
| Stage 6.2 | Lead Management Workspace (8 LWCs) | `0Affj00000etiNxCAI` |
| Stage 6.3 | Opportunity Pipeline Board (8 LWCs) | `0Affj00000etjS6CAI` |
| Stage 6.4.1 / 6.4.2 | `FollowUpController` & Follow-Up Manager (8 LWCs) | `0Affj00000etkftCAA` / `0Affj00000etmZdCAI` |
| Stage 6.5 | Sales Rep Performance Workspace (8 LWCs) | `0Affj00000ewLOPCA2` |
| Stage 6.6.2 | NVIDIA Nemotron Provider & Named Credentials | `0Affj00000ewNq2CAE` |
| Stage 6.6.3 | `SalesPilotAIContextService` | `0Affj00000ewUTKCA2` |
| Stage 6.6.4 | AI Sales Assistant (8 LWCs + Tab/FlexiPage) | `0Affj00000ewbubCAA` |
| Stage 6.6.6 | Telemetry feature mapping fix | `0Affj00000ewVqpCAE` |

## Rollback & Post-Deploy Notes

- Do **not** run destructive deployments.
- Keep `AI_Configuration__mdt.NVIDIA_Nemotron_Config.Is_Enabled__c = false` until manual External Credential Setup and explicit admin approval.
- Never commit `.sf/`, `.sfdx/`, `.env`, or API keys to Git.
