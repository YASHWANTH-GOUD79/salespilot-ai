# SalesPilot AI — AI Configuration Guide (v1.0)

## Safe-by-Default Posture

External AI is **disabled by default**:
- `AI_Configuration__mdt.NVIDIA_Nemotron_Config.Is_Enabled__c = false`
- `AI_Configuration__mdt.Default_AI_Config.Is_Enabled__c = false`
- `Daily_Rate_Limit__c = 40` requests/day
- `Max_Retries__c = 0` (no uncontrolled retries)
- Zero paid provider fallbacks

Core CRM features operate completely without external AI.

## Deployed Credential Metadata

- **Named Credential:** `SalesPilot_NVIDIA_API` (`https://integrate.api.nvidia.com/v1`, `calloutStatus = Enabled`, `generateAuthorizationHeader = false`)
- **External Credential:** `SalesPilot_NVIDIA_Auth` (`Custom` protocol, principal `NVIDIA_Principal`)
- **Requested Model:** `nvidia/nemotron-3.5-super-vl-120b-a12b` (API may return alias `private/nvidia/nemotron-3.5-super-120b-a12b`; both are preserved)

## Required Manual Setup (Admin Only)

1. Go to **Setup → Security → Named Credentials → External Credentials → SalesPilot NVIDIA Auth**.
2. Open **`NVIDIA_Principal`** and add your NVIDIA API key as an encrypted custom authentication parameter (never store keys in code, CMDT, or Git).
3. Add a **Custom Header**:
   - **Name:** `Authorization`
   - **Value:** `'Bearer ' & $Credential.SalesPilot_NVIDIA_Auth.<YourParamName>`
4. Under **Permission Set Mappings / Principal Access**, grant `SalesPilot_NVIDIA_Auth - NVIDIA_Principal` **only** to `SalesPilot_Admin` initially. Do **not** grant to `SalesPilot_Manager` or `SalesPilot_Rep` automatically.
5. Run **one** synthetic test request before broader use.
6. Only with explicit administrator approval, flip `AI_Configuration__mdt.NVIDIA_Nemotron_Config.Is_Enabled__c` to `true`.

## Troubleshooting

| Error Code | Meaning | Action |
|---|---|---|
| `AI_DISABLED` | `Is_Enabled__c = false` | Expected default until admin enables |
| `DAILY_LIMIT_REACHED` | 40 calls used today | Wait until next calendar day (UTC/org date) |
| `HTTP_401` | Invalid or missing API key | Verify External Credential secret & `Authorization` header |
| `HTTP_403` | Model/principal denied | Verify NVIDIA account access & principal mapping |
| `HTTP_404` | Wrong endpoint or model ID | Verify `/chat/completions` and `Model_Name__c` |
| `HTTP_429` | Provider rate limit | Pause and retry later; no automatic retries |
| `CALLOUT_EXCEPTION` | Timeout / network failure | Confirm Named Credential URL and timeout (30s default) |
| `LENGTH_EXHAUSTED` | Token limit hit with blank answer | Increase `maxTokens` (capped at `2048`) |
