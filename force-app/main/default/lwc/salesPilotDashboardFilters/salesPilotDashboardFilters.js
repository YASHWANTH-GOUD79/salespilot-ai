import { LightningElement, api } from 'lwc';

const RANGE_OPTIONS = [
    { label: 'All Time', value: 'ALL' },
    { label: 'Today', value: 'TODAY' },
    { label: 'This Week', value: 'THIS_WEEK' },
    { label: 'This Month', value: 'THIS_MONTH' },
    { label: 'This Quarter', value: 'THIS_QUARTER' },
    { label: 'This Year', value: 'THIS_YEAR' },
    { label: 'Custom Date Range', value: 'CUSTOM' }
];

export default class SalesPilotDashboardFilters extends LightningElement {
    @api selectedRange = 'ALL';
    @api lastRefreshedLabel = '';
    @api isLoading = false;

    customStart = '';
    customEnd = '';
    validationError = '';

    get rangeOptions() {
        return RANGE_OPTIONS;
    }

    get isCustomRange() {
        return this.selectedRange === 'CUSTOM';
    }

    handleRangeChange(event) {
        const nextRange = event.detail.value;
        this.validationError = '';
        this.selectedRange = nextRange;

        if (nextRange !== 'CUSTOM') {
            this.dispatchEvent(
                new CustomEvent('filterchange', {
                    detail: {
                        rangePreset: nextRange,
                        customStart: null,
                        customEnd: null
                    }
                })
            );
        }
    }

    handleStartChange(event) {
        this.customStart = event.detail.value;
        this.validationError = '';
    }

    handleEndChange(event) {
        this.customEnd = event.detail.value;
        this.validationError = '';
    }

    handleApplyCustom() {
        if (!this.customStart || !this.customEnd) {
            this.validationError = 'Please select both a start date and an end date.';
            return;
        }
        if (this.customStart > this.customEnd) {
            this.validationError = 'Start date must be on or before end date.';
            return;
        }
        this.validationError = '';
        this.dispatchEvent(
            new CustomEvent('filterchange', {
                detail: {
                    rangePreset: 'CUSTOM',
                    customStart: this.customStart,
                    customEnd: this.customEnd
                }
            })
        );
    }

    handleRefresh() {
        if (this.isLoading) {
            return;
        }
        this.dispatchEvent(new CustomEvent('refresh'));
    }
}
