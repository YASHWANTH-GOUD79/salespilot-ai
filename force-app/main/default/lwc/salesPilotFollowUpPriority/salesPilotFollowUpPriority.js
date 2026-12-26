import { LightningElement, api } from 'lwc';

export default class SalesPilotFollowUpPriority extends LightningElement {
    @api classification = '';
    @api priority = '';
    @api isOverdue = false;
    @api isEscalated = false;
    @api isClosed = false;

    get displayLabel() {
        if (this.isClosed) return 'Completed';
        if (this.isEscalated) return 'Escalated';
        if (this.isOverdue) return 'Overdue';
        if (this.classification === 'Hot' || this.priority === 'High') return 'Hot';
        if (this.classification === 'Warm' || this.priority === 'Normal') return 'Warm';
        if (this.classification === 'Cold' || this.priority === 'Low') return 'Cold';
        return this.priority || 'Normal';
    }

    get badgeClass() {
        if (this.isClosed) return 'fu-badge b-done';
        if (this.isEscalated) return 'fu-badge b-esc';
        if (this.isOverdue) return 'fu-badge b-overdue';
        if (this.classification === 'Hot' || this.priority === 'High') return 'fu-badge b-hot';
        if (this.classification === 'Warm' || this.priority === 'Normal') return 'fu-badge b-warm';
        return 'fu-badge b-cold';
    }

    get ariaLabel() {
        return `Follow-up status: ${this.displayLabel}`;
    }
}
