import { LightningElement, api } from 'lwc';

export default class SalesPilotLeadDetail extends LightningElement {
    @api leadRecord;
    @api interactions = [];
    @api insights = [];
    @api duplicateMatches = [];
    @api isLoading = false;
    @api isBusy = false;

    get hasDuplicates() {
        return Array.isArray(this.duplicateMatches) && this.duplicateMatches.length > 0;
    }

    get emailDisplay() { return this.leadRecord?.Email || '—'; }
    get phoneDisplay() { return this.leadRecord?.Phone || '—'; }
    get sourceDisplay() { return this.leadRecord?.LeadSource || '—'; }
    get industryDisplay() { return this.leadRecord?.Industry || '—'; }
    get regionDisplay() { return this.leadRecord?.Region__c || '—'; }
    get ownerDisplay() { return this.leadRecord?.Owner?.Name || '—'; }

    handleBack() {
        this.dispatchEvent(new CustomEvent('back'));
    }

    handleEdit() {
        this.dispatchEvent(new CustomEvent('edit', { detail: { leadRecord: this.leadRecord } }));
    }

    handleCheckDuplicates() {
        this.dispatchEvent(new CustomEvent('checkduplicates', { detail: { leadId: this.leadRecord?.Id } }));
    }

    handleRecalculate(event) {
        this.dispatchEvent(new CustomEvent('recalculate', { detail: event.detail }));
    }

    handleInsightApproval(event) {
        this.dispatchEvent(new CustomEvent('insightapproval', { detail: event.detail }));
    }

    handleOpenLead(event) {
        this.dispatchEvent(new CustomEvent('openlead', { detail: event.detail }));
    }
}
