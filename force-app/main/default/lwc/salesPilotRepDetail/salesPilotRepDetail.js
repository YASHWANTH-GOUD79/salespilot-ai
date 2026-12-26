import { LightningElement, api } from 'lwc';

const n = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));

export default class SalesPilotRepDetail extends LightningElement {
    @api rep;

    get repName() { return this.rep?.repName || 'Unassigned'; }
    get leadsOwned() { return n(this.rep?.leadsOwned); }
    get convertedLeads() { return n(this.rep?.convertedLeads); }
    get conversionRate() { return n(this.rep?.conversionRate).toFixed(1); }
    get openOpps() { return n(this.rep?.openOpportunities); }
    get pipelineAmount() { return n(this.rep?.pipelineAmount); }
    get wonRevenue() { return n(this.rep?.wonRevenue); }
    get completedFollowUps() { return n(this.rep?.completedFollowUps); }
    get overdueFollowUps() { return n(this.rep?.overdueFollowUps); }

    handleBack() {
        this.dispatchEvent(new CustomEvent('back'));
    }
}
