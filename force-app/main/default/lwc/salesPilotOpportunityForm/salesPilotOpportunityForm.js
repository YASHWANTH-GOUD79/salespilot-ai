import { LightningElement, api } from 'lwc';

const STAGES = [
    'Prospecting',
    'Qualification',
    'Needs Analysis',
    'Value Proposition',
    'Id. Decision Makers',
    'Perception Analysis',
    'Proposal/Price Quote',
    'Negotiation/Review',
    'Closed Won',
    'Closed Lost'
];

const LOSS_REASONS = ['Price', 'Competitor', 'No Budget', 'Timing', 'No Response', 'Other'];

export default class SalesPilotOpportunityForm extends LightningElement {
    @api opportunityRecord;
    @api presetStage = '';
    @api isSaving = false;

    form = {};
    errorMessage = '';

    connectedCallback() {
        const src = this.opportunityRecord || {};
        this.form = {
            Id: src.Id || null,
            Name: src.Name || '',
            StageName: this.presetStage || src.StageName || 'Prospecting',
            CloseDate: src.CloseDate || '',
            Amount: src.Amount ?? '',
            Probability: src.Probability ?? '',
            Loss_Reason__c: src.Loss_Reason__c || '',
            Description: src.Description || ''
        };
    }

    get isEdit() {
        return !!this.form.Id;
    }

    get modalTitle() {
        return this.isEdit ? 'Edit Opportunity' : 'New Opportunity';
    }

    get saveLabel() {
        return this.isSaving ? 'Saving...' : 'Save Opportunity';
    }

    get isClosedLost() {
        return this.form.StageName === 'Closed Lost';
    }

    get stageOptions() {
        return STAGES.map((s) => ({ label: s, value: s }));
    }

    get lossReasonOptions() {
        return LOSS_REASONS.map((r) => ({ label: r, value: r }));
    }

    handleChange(event) {
        const field = event.currentTarget.dataset.field;
        const val = event.detail && event.detail.value !== undefined ? event.detail.value : event.target.value;
        this.form = { ...this.form, [field]: val };
        this.errorMessage = '';
    }

    handleCancel() {
        this.dispatchEvent(new CustomEvent('cancel'));
    }

    handleSave() {
        if (this.isSaving) {
            return;
        }
        if (!this.form.Name?.trim() || !this.form.StageName || !this.form.CloseDate) {
            this.errorMessage = 'Opportunity Name, Stage, and Close Date are required.';
            return;
        }
        if (this.isClosedLost && !this.form.Loss_Reason__c) {
            this.errorMessage = 'Please select a Loss Reason when closing an Opportunity as Lost.';
            return;
        }
        const payload = {
            Name: this.form.Name.trim(),
            StageName: this.form.StageName,
            CloseDate: this.form.CloseDate,
            Description: this.form.Description
        };
        if (this.form.Id) payload.Id = this.form.Id;
        if (this.form.Amount !== '' && this.form.Amount !== null) payload.Amount = Number(this.form.Amount);
        if (this.form.Probability !== '' && this.form.Probability !== null) payload.Probability = Number(this.form.Probability);
        if (this.isClosedLost) payload.Loss_Reason__c = this.form.Loss_Reason__c;

        this.dispatchEvent(new CustomEvent('save', { detail: { opportunity: payload, isEdit: this.isEdit } }));
    }
}
