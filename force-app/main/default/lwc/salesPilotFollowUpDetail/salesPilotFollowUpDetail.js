import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';

export default class SalesPilotFollowUpDetail extends NavigationMixin(LightningElement) {
    @api item;
    @api isLoading = false;
    @api isBusy = false;

    get canAct() { return !this.item?.isClosed; }
    get hasLead() { return !!this.item?.leadId; }
    get ownerDisplay() { return this.item?.ownerName || 'Unassigned'; }
    get activityDateDisplay() { return this.item?.activityDate || '—'; }
    get leadScoreDisplay() { return this.item?.leadScore ?? 0; }
    get escalationText() { return this.item?.isEscalated ? 'Escalated' : 'Not Escalated'; }

    handleBack() {
        this.dispatchEvent(new CustomEvent('back'));
    }

    handleReschedule() {
        this.dispatchEvent(new CustomEvent('rescheduletask', { detail: { item: this.item } }));
    }

    handleComplete() {
        this.dispatchEvent(new CustomEvent('completetask', { detail: { taskId: this.item.taskId, subject: this.item.subject } }));
    }

    handleOpenLeadWorkspace() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: { apiName: 'SalesPilot_Leads' }
        });
    }
}
