import { LightningElement, api } from 'lwc';

const OPTIONS = [
    { label: 'General Sales Guidance', value: 'GENERAL_SALES_CONTEXT' },
    { label: 'Sales Analytics Summary', value: 'SALES_ANALYTICS_CONTEXT' },
    { label: 'Follow-Up Summary', value: 'FOLLOWUP_CONTEXT' },
    { label: 'Lead Context (requires Lead record)', value: 'LEAD_CONTEXT' },
    { label: 'Opportunity Context (requires Opp record)', value: 'OPPORTUNITY_CONTEXT' }
];

export default class SalesPilotAIContextPanel extends LightningElement {
    @api selectedCategory = 'GENERAL_SALES_CONTEXT';
    @api contextNote = '';
    @api recordId;
    @api isBusy = false;

    get categoryOptions() { return OPTIONS; }

    get needsRecordId() {
        return !this.recordId && (this.selectedCategory === 'LEAD_CONTEXT' || this.selectedCategory === 'OPPORTUNITY_CONTEXT');
    }

    handleCategoryChange(event) {
        this.dispatchEvent(new CustomEvent('categorychange', { detail: { category: event.detail.value } }));
    }
}
