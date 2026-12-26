import { LightningElement, api } from 'lwc';

export default class SalesPilotOpportunityKanban extends LightningElement {
    @api columns = [];
    @api isLoading = false;

    get hasColumns() {
        return Array.isArray(this.columns) && this.columns.length > 0;
    }
}
