import { LightningElement, api } from 'lwc';

const SUGGESTIONS = [
    { label: "Explain this lead's score.", category: 'LEAD_CONTEXT' },
    { label: 'Summarize my accessible pipeline.', category: 'SALES_ANALYTICS_CONTEXT' },
    { label: 'Which follow-ups are overdue?', category: 'FOLLOWUP_CONTEXT' },
    { label: 'Explain the risks in this opportunity.', category: 'OPPORTUNITY_CONTEXT' },
    { label: 'Give me three sales improvement recommendations.', category: 'SALES_ANALYTICS_CONTEXT' },
    { label: 'Summarize current sales performance.', category: 'SALES_ANALYTICS_CONTEXT' }
];

export default class SalesPilotAISuggestions extends LightningElement {
    @api isBusy = false;

    get suggestions() {
        return SUGGESTIONS;
    }

    handlePick(event) {
        if (this.isBusy) return;
        this.dispatchEvent(new CustomEvent('selectsuggestion', {
            detail: {
                prompt: event.currentTarget.dataset.prompt,
                category: event.currentTarget.dataset.category
            }
        }));
    }
}
