import { LightningElement, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import getExecutiveDashboard from '@salesforce/apex/SalesAnalyticsService.getExecutiveDashboard';

export default class SalesPilotRepWorkspace extends LightningElement {
    rangePreset = 'ALL';
    customStart = null;
    customEnd = null;
    searchTerm = '';

    dashboard = null;
    selectedRep = null;
    errorMessage = '';
    isLoading = true;
    wiredResult;

    @wire(getExecutiveDashboard, {
        rangePreset: '$rangePreset',
        customStart: '$customStart',
        customEnd: '$customEnd'
    })
    wiredData(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.dashboard = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.dashboard = null;
            this.errorMessage = result.error?.body?.message || 'Unable to load sales representative performance.';
        }
    }

    get filteredReps() {
        const list = this.dashboard?.repPerformance || [];
        const term = (this.searchTerm || '').toLowerCase();
        if (!term) return list;
        return list.filter((r) => (r.repName || '').toLowerCase().includes(term));
    }

    handleFilterChange(event) {
        this.isLoading = true;
        this.selectedRep = null;
        this.rangePreset = event.detail.rangePreset;
        this.customStart = event.detail.customStart;
        this.customEnd = event.detail.customEnd;
    }

    handleSearchChange(event) {
        this.searchTerm = event.detail.searchTerm || '';
    }

    handleSelectRep(event) {
        this.selectedRep = event.detail.rep;
    }

    handleBack() {
        this.selectedRep = null;
    }

    async handleRefresh() {
        if (!this.wiredResult) return;
        this.isLoading = true;
        this.errorMessage = '';
        try {
            await refreshApex(this.wiredResult);
        } catch (err) {
            this.errorMessage = err?.body?.message || 'Unable to refresh performance metrics.';
        } finally {
            this.isLoading = false;
        }
    }
}
