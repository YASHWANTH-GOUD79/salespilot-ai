import { LightningElement, api } from 'lwc';

export default class SalesPilotOpportunityDetail extends LightningElement {
    @api opportunityRecord;
    @api interactions = [];
    @api isLoading = false;
    @api isBusy = false;

    get accountDisplay() { return this.opportunityRecord?.Account?.Name || 'No Account linked'; }
    get amountDisplay() { return this.opportunityRecord?.Amount ?? 0; }
    get probabilityDisplay() { return this.opportunityRecord?.Probability ?? 0; }
    get closeDateDisplay() { return this.opportunityRecord?.CloseDate || '—'; }
    get ownerDisplay() { return this.opportunityRecord?.Owner?.Name || '—'; }
    get lastActivityDisplay() { return this.opportunityRecord?.Last_Activity_Date__c || 'None recorded'; }
    get descriptionDisplay() { return this.opportunityRecord?.Description || 'No description provided.'; }

    get interactionCount() { return Array.isArray(this.interactions) ? this.interactions.length : 0; }
    get hasInteractions() { return this.interactionCount > 0; }

    handleBack() {
        this.dispatchEvent(new CustomEvent('back'));
    }

    handleEdit() {
        this.dispatchEvent(new CustomEvent('edit', { detail: { opportunityRecord: this.opportunityRecord } }));
    }

    handleRecalculate(event) {
        this.dispatchEvent(new CustomEvent('recalculate', { detail: event.detail }));
    }
}
