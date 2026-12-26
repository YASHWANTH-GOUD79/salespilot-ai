import { LightningElement, api } from 'lwc';

export default class SalesPilotFollowUpFilters extends LightningElement {
    @api isLoading = false;

    searchTerm = '';
    statusFilter = 'ALL';
    priorityFilter = 'ALL';
    dueWindow = 'ALL';
    timer;

    get statusOptions() {
        return [
            { label: 'All Follow-Ups', value: 'ALL' },
            { label: 'Open', value: 'OPEN' },
            { label: 'Completed', value: 'COMPLETED' },
            { label: 'Overdue', value: 'OVERDUE' },
            { label: 'Escalated', value: 'ESCALATED' }
        ];
    }

    get priorityOptions() {
        return [
            { label: 'All Priorities', value: 'ALL' },
            { label: 'Hot (High)', value: 'HOT' },
            { label: 'Warm (Normal)', value: 'WARM' },
            { label: 'Cold (Low)', value: 'COLD' }
        ];
    }

    get dueWindowOptions() {
        return [
            { label: 'Any Date', value: 'ALL' },
            { label: 'Due Today', value: 'TODAY' },
            { label: 'Due This Week', value: 'WEEK' }
        ];
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value || '';
        window.clearTimeout(this.timer);
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.timer = window.setTimeout(() => this.emit(), 300);
    }

    handleStatusChange(event) {
        this.statusFilter = event.detail.value;
        this.emit();
    }

    handlePriorityChange(event) {
        this.priorityFilter = event.detail.value;
        this.emit();
    }

    handleDueWindowChange(event) {
        this.dueWindow = event.detail.value;
        this.emit();
    }

    handleClear() {
        this.searchTerm = '';
        this.statusFilter = 'ALL';
        this.priorityFilter = 'ALL';
        this.dueWindow = 'ALL';
        this.emit();
    }

    handleRefresh() {
        this.dispatchEvent(new CustomEvent('refresh'));
    }

    emit() {
        this.dispatchEvent(
            new CustomEvent('filterchange', {
                detail: {
                    searchTerm: this.searchTerm.trim(),
                    statusFilter: this.statusFilter,
                    priorityFilter: this.priorityFilter,
                    dueWindow: this.dueWindow
                }
            })
        );
    }
}
