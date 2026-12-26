import { LightningElement, api } from 'lwc';

export default class SalesPilotFollowUpForm extends LightningElement {
    @api mode = 'CREATE'; // 'CREATE' or 'RESCHEDULE'
    @api leadOptions = [];
    @api targetItem;
    @api isSaving = false;

    selectedLeadId = '';
    newDueAt = '';
    errorMessage = '';

    connectedCallback() {
        if (this.mode === 'RESCHEDULE' && this.targetItem?.followUpDueAt) {
            this.newDueAt = this.targetItem.followUpDueAt;
        }
    }

    get isCreateMode() {
        return this.mode === 'CREATE';
    }

    get modalTitle() {
        return this.isCreateMode ? 'New Follow-Up Task' : 'Reschedule Follow-Up';
    }

    get submitLabel() {
        if (this.isSaving) return 'Saving...';
        return this.isCreateMode ? 'Create Follow-Up' : 'Save New Time';
    }

    get leadComboOptions() {
        return (this.leadOptions || []).map((ld) => ({
            label: `${ld.name} (${ld.company || 'No Company'}) — ${ld.classification || 'Unscored'}`,
            value: ld.id
        }));
    }

    handleLeadChange(event) {
        this.selectedLeadId = event.detail.value;
        this.errorMessage = '';
    }

    handleDateTimeChange(event) {
        this.newDueAt = event.detail.value;
        this.errorMessage = '';
    }

    handleCancel() {
        this.dispatchEvent(new CustomEvent('cancel'));
    }

    handleSubmit() {
        if (this.isSaving) return;

        if (this.isCreateMode) {
            if (!this.selectedLeadId) {
                this.errorMessage = 'Please select an open Lead.';
                return;
            }
            this.dispatchEvent(new CustomEvent('submitcreate', { detail: { leadId: this.selectedLeadId } }));
        } else {
            if (!this.newDueAt) {
                this.errorMessage = 'Please select a valid due date and time.';
                return;
            }
            this.dispatchEvent(
                new CustomEvent('submitreschedule', {
                    detail: { taskId: this.targetItem?.taskId, newDueAt: this.newDueAt }
                })
            );
        }
    }
}
