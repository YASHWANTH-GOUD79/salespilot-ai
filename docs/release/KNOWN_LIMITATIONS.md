# SalesPilot AI — Known Limitations (v1.0)

1. **External AI Pending Manual Credential Setup:**
   - `SalesPilot_NVIDIA_Auth - NVIDIA_Principal` requires manual entry of the encrypted NVIDIA API key, `Authorization` custom header, and principal access for `SalesPilot_Admin` in Salesforce Setup. Live NVIDIA API callouts have not yet been executed from inside Salesforce.
2. **Standard Object OWDs Unchanged:**
   - `Lead` (`ReadWriteTransfer`), `Opportunity`/`Account`/`Contact` (`ReadWrite`), and `Campaign` (`FullAccess`) retain their org default sharing. Custom objects (`Lead_Insight__c`, `Sales_Interaction__c`, `Sales_Target__c`, `AI_Usage_Log__c`) are `Private`.
3. **TOCTOU Window on Daily AI Limit:**
   - `Daily_Rate_Limit__c = 40` is checked via `COUNT()` before the callout and logged after the callout (to avoid DML-before-callout exceptions). Simultaneous burst requests at `39/40` could briefly exceed 40 calls.
4. **No Live Daily AI Usage Counter Endpoint:**
   - The `salesPilotAIStatus` header displays the AI enabled/disabled state, provider, model, and last response token count (no `@AuraEnabled` endpoint returns today's remaining request count).
5. **Local LWC Jest/ESLint Not Run:**
   - `node_modules/` is not installed in the repository; LWC verification relied on Salesforce compilation and deployment validation.
6. **Pre-Existing Unrelated Org Test Failures:**
   - 7 DreamHouse sample app tests (`FileUtilitiesTest`, `TestSampleDataController`, `TestPropertyController`) fail in `SalesPilotOrg` due to a pre-existing required field (`Street_Address__c`). All 50 SalesPilot AI tests pass (`100%`).
7. **Git Identity Unset:**
   - Local Git `user.name` and `user.email` are not configured; no commits were invented.
8. **Follow-Up Notifications & Reminder Flow:**
   - `FollowUpService` and `SalesFollowUpBatch` track exact DateTime due/reminder/escalation timestamps and flip `Lead.Is_Escalated__c`, but notification-delivery Flows are deferred past v1.0.
