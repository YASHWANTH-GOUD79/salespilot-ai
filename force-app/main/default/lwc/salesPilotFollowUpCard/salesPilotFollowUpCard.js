import { LightningElement, api } from 'lwc';

export default class SalesPilotFollowUpCard extends LightningElement {
    @api item;
    @api isBusy = false;

    get canAct() {
        return !this.item?.isClosed;
    }

    get cardClass() {
        if (this.item?.isEscalated) return 'fu-card border-esc';
        if (this.item?.isOverdue) return 'fu-card border-overdue';
        return 'fu-card';
    }

    get leadSummary() {
        if (!this.item?.leadName) return 'No accessible Lead linked';
        return this.item.leadCompany ? `${this.item.leadName} • ${this.item.leadCompany}` : this.item.leadName;
    }

    get ownerDisplay() {
        return this.item?.ownerName || 'Unassigned';
    }

    get activityDateDisplay() {
        return this.item?.activityDate || '—';
    }

    handleView() {
        this.dispatchEvent(new CustomEvent('viewtask', { detail: { taskId: this.item.taskId }, bubbles: true, composed: true }));
    }

    handleReschedule() {
        this.dispatchEvent(new CustomEvent('rescheduletask', { detail: { item: this.item }, bubbles: true, composed: true }));
    }

    handleComplete() {
        this.dispatchEvent(new CustomEvent('completetask', { detail: { taskId: this.item.taskId, subject: this.item.subject }, bubbles: true, composed: true }));
    }
}
