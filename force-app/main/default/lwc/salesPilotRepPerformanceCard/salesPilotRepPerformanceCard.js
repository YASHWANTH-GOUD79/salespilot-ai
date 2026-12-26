import { LightningElement, api } from 'lwc';

const n = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));

export default class SalesPilotRepPerformanceCard extends LightningElement {
    @api rep;

    get repName() { return this.rep?.repName || 'Unassigned'; }
    get leadsOwned() { return n(this.rep?.leadsOwned); }
    get conversionRate() { return n(this.rep?.conversionRate).toFixed(1); }
    get openOpps() { return n(this.rep?.openOpportunities); }
    get pipelineAmount() { return n(this.rep?.pipelineAmount); }
    get wonRevenue() { return n(this.rep?.wonRevenue); }
    get ariaLabel() { return `View performance details for ${this.repName}`; }

    handleSelect() {
        this.dispatchEvent(new CustomEvent('selectrep', { detail: { rep: this.rep }, bubbles: true, composed: true }));
    }

    handleKeyDown(event) {
        if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            this.handleSelect();
        }
    }
}
