import { LightningElement, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import getExecutiveDashboard from '@salesforce/apex/SalesAnalyticsService.getExecutiveDashboard';

export default class SalesPilotDashboard extends LightningElement {
    rangePreset = 'ALL';
    customStart = null;
    customEnd = null;

    dashboard = null;
    errorMessage = '';
    isLoading = true;
    lastRefreshedLabel = '';

    wiredResult;

    @wire(getExecutiveDashboard, {
        rangePreset: '$rangePreset',
        customStart: '$customStart',
        customEnd: '$customEnd'
    })
    wiredDashboard(result) {
        this.wiredResult = result;
        this.isLoading = false;

        if (result.data) {
            this.dashboard = result.data;
            this.errorMessage = '';
            this.stampRefreshed();
        } else if (result.error) {
            this.dashboard = null;
            this.errorMessage = this.extractSafeMessage(result.error);
        }
    }

    get showSkeleton() {
        return this.isLoading && !this.dashboard;
    }

    get hasDashboard() {
        return !!this.dashboard && !this.showSkeleton;
    }

    get skeletonItems() {
        return ['s1', 's2', 's3', 's4', 's5', 's6', 's7', 's8'];
    }

    handleFilterChange(event) {
        const { rangePreset, customStart, customEnd } = event.detail;
        if (
            rangePreset === this.rangePreset &&
            customStart === this.customStart &&
            customEnd === this.customEnd
        ) {
            return;
        }
        this.isLoading = true;
        this.errorMessage = '';
        this.rangePreset = rangePreset;
        this.customStart = customStart;
        this.customEnd = customEnd;
    }

    async handleRefresh() {
        if (!this.wiredResult) {
            return;
        }
        this.isLoading = true;
        this.errorMessage = '';
        try {
            await refreshApex(this.wiredResult);
            this.stampRefreshed();
        } catch (err) {
            this.errorMessage = this.extractSafeMessage(err);
        } finally {
            this.isLoading = false;
        }
    }

    stampRefreshed() {
        const now = new Date();
        this.lastRefreshedLabel = now.toLocaleTimeString([], {
            hour: '2-digit',
            minute: '2-digit',
            second: '2-digit'
        });
    }

    extractSafeMessage(error) {
        if (error && error.body && typeof error.body.message === 'string') {
            return error.body.message;
        }
        return 'Unable to load dashboard metrics. Please verify your permissions and try again.';
    }
}
