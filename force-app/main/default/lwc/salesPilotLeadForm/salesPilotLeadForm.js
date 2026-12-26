import { LightningElement, api } from 'lwc';

export default class SalesPilotLeadForm extends LightningElement {
    @api leadRecord;
    @api isSaving = false;

    form = {};
    errorMessage = '';

    connectedCallback() {
        const src = this.leadRecord || {};
        this.form = {
            Id: src.Id || null,
            FirstName: src.FirstName || '',
            LastName: src.LastName || '',
            Company: src.Company || '',
            Email: src.Email || '',
            Phone: src.Phone || '',
            Industry: src.Industry || '',
            LeadSource: src.LeadSource || '',
            Status: src.Status || 'Open - Not Contacted',
            Region__c: src.Region__c || '',
            Budget_Fit__c: src.Budget_Fit__c || 'Unknown',
            Customer_Interest__c: src.Customer_Interest__c || 'None',
            Purchase_Timeline__c: src.Purchase_Timeline__c || 'Unknown'
        };
    }

    get isEdit() {
        return !!this.form.Id;
    }

    get modalTitle() {
        return this.isEdit ? 'Edit Lead' : 'New Lead';
    }

    get saveLabel() {
        return this.isSaving ? 'Saving...' : 'Save Lead';
    }

    get sourceOptions() {
        return [
            { label: '— None —', value: '' },
            { label: 'Web', value: 'Web' },
            { label: 'Phone Inquiry', value: 'Phone Inquiry' },
            { label: 'Partner Referral', value: 'Partner Referral' },
            { label: 'Purchased List', value: 'Purchased List' },
            { label: 'Other', value: 'Other' }
        ];
    }

    get statusOptions() {
        return [
            { label: 'Open - Not Contacted', value: 'Open - Not Contacted' },
            { label: 'Working - Contacted', value: 'Working - Contacted' },
            { label: 'Qualified', value: 'Qualified' },
            { label: 'Unqualified', value: 'Unqualified' }
        ];
    }

    get regionOptions() {
        return [
            { label: '— None —', value: '' },
            { label: 'North', value: 'North' },
            { label: 'South', value: 'South' },
            { label: 'East', value: 'East' },
            { label: 'West', value: 'West' },
            { label: 'Global', value: 'Global' }
        ];
    }

    get budgetOptions() {
        return [
            { label: 'High', value: 'High' },
            { label: 'Medium', value: 'Medium' },
            { label: 'Low', value: 'Low' },
            { label: 'Unknown', value: 'Unknown' }
        ];
    }

    get interestOptions() {
        return [
            { label: 'High', value: 'High' },
            { label: 'Medium', value: 'Medium' },
            { label: 'Low', value: 'Low' },
            { label: 'None', value: 'None' }
        ];
    }

    get timelineOptions() {
        return [
            { label: 'Immediate', value: 'Immediate' },
            { label: '1-3 Months', value: '1-3 Months' },
            { label: '3-6 Months', value: '3-6 Months' },
            { label: '6+ Months', value: '6+ Months' },
            { label: 'Unknown', value: 'Unknown' }
        ];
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
        if (!this.form.LastName?.trim() || !this.form.Company?.trim()) {
            this.errorMessage = 'Last Name and Company are required.';
            return;
        }
        if (this.form.Email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(this.form.Email.trim())) {
            this.errorMessage = 'Please enter a valid email address.';
            return;
        }
        this.errorMessage = '';

        const payload = { ...this.form };
        if (!payload.Id) {
            delete payload.Id;
        }
        this.dispatchEvent(new CustomEvent('save', { detail: { lead: payload, isEdit: this.isEdit } }));
    }
}
