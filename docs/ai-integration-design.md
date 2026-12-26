# SalesPilot AI — AI Integration Design

**Document Version:** 1.0  
**Phase:** Phase 3 — Architecture and Database Design

---

## 1. Design Philosophy
External AI in SalesPilot AI is **optional, provider-independent, privacy-first, validated, and human-approved**.
If the AI provider is disabled, unconfigured, rate-limited, slow, or returns malformed output, the entire CRM remains 100% operational and falls back seamlessly to deterministic Salesforce-native business rules.

---

## 2. Provider-Independent Adapter Architecture

```mermaid
flowchart LR
    LWC["aiSalesAssistant (LWC)"] --> Ctrl["AIAnalysisController"]
    Ctrl --> Usage["AIUsageService<br/>(Rate Limit Check)"]
    Ctrl --> Factory["AIProviderFactory<br/>(Reads AI_Configuration__mdt)"]
    Factory --> Iface["AIProvider (Interface)"]
    Iface --> Gemini["GeminiAIProvider<br/>(Primary Free-Tier Candidate)"]
    Iface --> CF["CloudflareAIProvider<br/>(Alternate Candidate)"]
    Iface --> Fallback["RuleBasedFallbackProvider<br/>(Native Deterministic Fallback)"]
    Gemini --> NC["Named Credential"]
    CF --> NC
    Gemini --> Val["AIResponseValidator<br/>(Strict JSON Schema Check)"]
    CF --> Val
    Val -->|Valid| Ctrl
    Val -->|Invalid| Fallback
    Fallback --> Ctrl
    Ctrl --> Log["AIUsageService<br/>(Writes AI_Usage_Log__c, No PII)"]
```

---

## 3. Free-Tier Provider Comparison (To Be Finalized in Phase 8)

| Provider | Strengths | Limitations / Considerations | Auth via Named Credential |
| :--- | :--- | :--- | :--- |
| **Google Gemini API** *(Primary candidate)* | Structured JSON output support, fast latency (`gemini-2.0-flash`), generous developer free tier for demos. | Free tier has RPM/RPD caps; must not assume unlimited traffic. Requires Google AI Studio API key stored in External Credential. | Yes (Custom Header `x-goog-api-key` or query param via External Credential) |
| **Cloudflare Workers AI** *(Alternate candidate)* | Open-weights models (Llama/Mistral), edge latency, free daily neuron allocation. | Slightly more verbose JSON adherence; daily neuron quota limits. | Yes (Bearer Token via External Credential) |
| **RuleBasedFallbackProvider** *(Always enabled)* | Zero cost, zero external dependency, instant response, 100% deterministic. | Static template-based insights rather than generative prose. | Not required |

> **Security Rule:** Do **not** expose local computer ports publicly or store API keys in Apex, Custom Metadata, LWC, or Git.

---

## 4. Supported AI Use Cases (7)

| Feature (`Feature_Name__c`) | Input Context (Non-PII Only) | Output Persisted? | Human Approval Required? |
| :--- | :--- | :--- | :--- |
| `Lead Analysis` | Industry, Budget Fit, Interest, Timeline, Engagement Count, Lead Score & Classification, recent objection category | Optional save to `Lead_Insight__c` | Yes |
| `Customer Summary` | Aggregated non-PII interaction counts, outcomes, sentiments, stage | Optional save to `Lead_Insight__c` | Yes |
| `Email Draft` | Industry, goal, classification, objection category (placeholders `[Contact Name]`, `[Company]` instead of sending real PII) | Optional save to `Lead_Insight__c.Draft_Content__c` | Yes (NEVER auto-sent) |
| `Next Action` | Lead Score, Classification, days since last activity, open task status | Optional save to `Lead_Insight__c.Recommended_Action__c` | Yes |
| `Objection Analysis` | Objection category + sanitized summary snippet | Optional save to `Lead_Insight__c` | Yes |
| `Opportunity Risk` | Stage, days in stage, days to close, amount band, Deal Health score, recent outcomes | Optional save to `Lead_Insight__c` / `Opportunity.Risk_Summary__c` | Yes |
| `Performance Summary` | Aggregated team KPIs (no personal employee emails) | Read-only display / optional note | Yes |

---

## 5. Standard JSON Response Schema

Every external AI provider must return JSON matching this strict contract:

```json
{
  "summary": "string (max 1500 chars, required)",
  "recommendedActions": [
    "string (max 250 chars, 1 to 5 items, required)"
  ],
  "riskLevel": "Low | Medium | High (required)",
  "confidenceScore": 0,
  "emailDraft": "string (max 3000 chars, optional)",
  "objectionStrategy": "string (max 1000 chars, optional)"
}
```

### `AIResponseValidator` Checks
1. Payload is non-empty and valid JSON object.
2. Required keys (`summary`, `recommendedActions`, `riskLevel`) exist with exact expected types.
3. `riskLevel` is strictly one of `Low`, `Medium`, `High`.
4. `confidenceScore` (if present) is numeric between `0` and `100`.
5. `recommendedActions` contains 1–5 non-empty strings.
6. All strings are stripped of HTML/script tags and safely truncated to Salesforce field max lengths.
7. Any validation failure discards the response, logs `Request_Status__c = 'Validation Failed'`, and invokes `RuleBasedFallbackProvider`.

---

## 6. Prompt Template Strategy
Prompt templates will be stored under `ai/prompts/` in the repository (for version control and review) and constructed with strict **system instructions**:
- Respond **only** in valid JSON matching the schema above.
- Never invent CRM metrics, prices, or legal commitments not provided in context.
- Never generate executable code or HTML markup.
- Keep recommendations concise, business-focused, and actionable for SMB sales reps.

---

## 7. Named Credential Design
- **Named Credential API Name:** `SalesPilot_AI_Provider` (configured in org during Phase 8; metadata XML template excludes secrets).
- **External Credential:** `SalesPilot_AI_Auth` (Custom authentication protocol with encrypted secret header parameter configured manually inside Salesforce Setup — never committed to Git).
- **Permission Set Assignment:** External Credential Principal access granted only to `SalesPilot_Admin`, `SalesPilot_Manager`, and `SalesPilot_Rep` as needed for server-side callouts.

---

## 8. Timeout, Rate Limit, Retry & Fallback Policy

| Scenario | Behavior | `AI_Usage_Log__c.Request_Status__c` |
| :--- | :--- | :--- |
| `AI_Configuration__mdt.Is_Enabled__c = false` | Skip callout; serve `RuleBasedFallbackProvider` immediately | `Disabled` (`Fallback_Used__c = true`) |
| Daily count ≥ `Daily_Rate_Limit__c` | Skip callout; serve `RuleBasedFallbackProvider` | `Rate Limited` (`Fallback_Used__c = true`) |
| HTTP `200` + valid JSON | Return AI result with `"External AI"` badge | `Success` (`Fallback_Used__c = false`) |
| HTTP `200` + invalid JSON / schema mismatch | Discard output; serve `RuleBasedFallbackProvider` | `Validation Failed` (`Fallback_Used__c = true`) |
| HTTP `429` | Do NOT retry; serve `RuleBasedFallbackProvider` | `Rate Limited` (`Fallback_Used__c = true`) |
| HTTP `502` / `503` / `504` | Retry once (if `Max_Retries__c >= 1`); on second failure serve fallback | `Error` (`Fallback_Used__c = true`) |
| HTTP `400` / `401` / `403` / `500` / Timeout | Do NOT retry; serve `RuleBasedFallbackProvider` | `Error` (`Fallback_Used__c = true`) |

---

## 9. Human-in-the-Loop Controls
- **No Auto-Send:** Email drafts are displayed in an editable preview with **Copy Draft** and **Save Draft for Review**.
- **No Auto-Stage Changes:** Opportunity risk summaries never modify `StageName`, `Amount`, or `CloseDate`.
- **Approval Audit:** Saved AI insights default to `Approval_Status__c = 'Pending Review'`, transitioning to `Approved` or `Rejected` only when a user clicks an explicit action (`Approved_By__c` and `Approved_Date__c` recorded).

---

## 10. Privacy Guardrails
- Outbound payloads **exclude** `FirstName`, `LastName`, `Email`, `Phone`, `MobilePhone`, `Street`, `City`, `PostalCode`, and Salesforce record IDs.
- `AI_Usage_Log__c` stores **telemetry only** — zero prompt text, zero response text, zero PII.
