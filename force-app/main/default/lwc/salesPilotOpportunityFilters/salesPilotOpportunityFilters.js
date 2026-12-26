import { LightningElement, api } from 'lwc';

export default class SalesPilotOpportunityFilters extends LightningElement {
    @api isLoading = false;

    searchTerm = '';
    scope = 'OPEN';
    dealHealth = '';
    sortBy = 'CloseDate';

    get scopeOptions() {
        return [
            { label: 'Open Pipeline', value: 'OPEN' },
            { label: 'All Deals', value: 'ALL' },
            { label: 'Overdue Open', value: 'OVERDUE' },
            { label: 'Closed Won', value: 'WON' },
            { label: 'Closed Lost', value: 'LOST' }
        ];
    }

    get healthOptions() {
        return [
            { label: 'All Health', value: '' },
            { label: 'Healthy', value: 'Healthy' },
            { label: 'At Risk', value: 'At Risk' },
            { label: 'Critical', value: 'Critical' }
        ];
    }

    get sortOptions() {
        return [
            { label: 'Close Date', value: 'CloseDate' },
            { label: 'Amount (High–Low)', value: 'Amount' },
            { label: 'Probability', value: 'Probability' },
            { label: 'Health Score', value: 'Deal_Health_Score__c' }
        ];
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value || '';
        this.emit();
    }

    handleScopeChange(event) {
        this.scope = event.detail.value;
        this.emit();
    }

    handleHealthChange(event) {
        this.dealHealth = event.detail.value || '';
        this.emit();
    }

    handleSortChange(event) {
        this.sortBy = event.detail.value;
        this.emit();
    }

    handleClear() {
        this.searchTerm = '';
        this.scope = 'OPEN';
        this.dealHealth = '';
        this.sortBy = 'CloseDate';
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
                    scope: this.scope,
                    dealHealth: this.dealHealth,
                    sortBy: this.sortBy
                }
            })
        );
    }
}
