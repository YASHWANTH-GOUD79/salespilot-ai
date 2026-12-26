import { LightningElement, api } from 'lwc';

const CLASSIFICATION_OPTIONS = [
    { label: 'All Classifications', value: '' },
    { label: 'Hot', value: 'Hot' },
    { label: 'Warm', value: 'Warm' },
    { label: 'Cold', value: 'Cold' },
    { label: 'Unscored', value: 'Unscored' }
];

const STATUS_OPTIONS = [
    { label: 'All Statuses', value: '' },
    { label: 'Open - Not Contacted', value: 'Open - Not Contacted' },
    { label: 'Working - Contacted', value: 'Working - Contacted' },
    { label: 'Qualified', value: 'Qualified' },
    { label: 'Unqualified', value: 'Unqualified' }
];

export default class SalesPilotLeadFilters extends LightningElement {
    @api isLoading = false;

    searchTerm = '';
    classification = '';
    status = '';
    duplicatesOnly = false;
    searchTimer;

    get classificationOptions() {
        return CLASSIFICATION_OPTIONS;
    }

    get statusOptions() {
        return STATUS_OPTIONS;
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value || '';
        window.clearTimeout(this.searchTimer);
        // Debounce to avoid unnecessary Apex calls on every keystroke
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.searchTimer = window.setTimeout(() => {
            this.emitFilters();
        }, 300);
    }

    handleClassificationChange(event) {
        this.classification = event.detail.value || '';
        this.emitFilters();
    }

    handleStatusChange(event) {
        this.status = event.detail.value || '';
        this.emitFilters();
    }

    handleDuplicatesToggle(event) {
        this.duplicatesOnly = event.target.checked;
        this.emitFilters();
    }

    handleClear() {
        this.searchTerm = '';
        this.classification = '';
        this.status = '';
        this.duplicatesOnly = false;
        this.emitFilters();
    }

    handleRefresh() {
        this.dispatchEvent(new CustomEvent('refresh'));
    }

    emitFilters() {
        this.dispatchEvent(
            new CustomEvent('filterchange', {
                detail: {
                    searchTerm: this.searchTerm.trim(),
                    classification: this.classification,
                    status: this.status,
                    duplicatesOnly: this.duplicatesOnly
                }
            })
        );
    }
}
