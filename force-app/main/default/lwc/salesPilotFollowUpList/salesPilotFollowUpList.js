import { LightningElement, api } from 'lwc';

export default class SalesPilotFollowUpList extends LightningElement {
    @api items = [];
    @api isLoading = false;
    @api isBusy = false;

    get hasItems() {
        return Array.isArray(this.items) && this.items.length > 0;
    }
}
