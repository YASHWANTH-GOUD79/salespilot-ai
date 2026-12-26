/**
 * @description Pure provider-independent AI adapter interface for SalesPilot AI.
 */
public interface SalesPilotAIProvider {
    SalesPilotAIModels.AIResponse generate(SalesPilotAIModels.AIRequest request, AI_Configuration__mdt config);
}
