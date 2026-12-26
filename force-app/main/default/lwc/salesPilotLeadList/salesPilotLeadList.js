import { LightningElement, api } from 'lwc';

const COLUMNS = [
    {
        label: 'Lead Name', fieldName: 'Name', type: 'button', sortable: true,
        typeAttributes: { label: { fieldName: 'Name' }, name: 'view', variant: 'base' }
    },
    { label: 'Company', fieldName: 'Company', type: 'text', sortable: true },
    { label: 'Email', fieldName: 'Email', type: 'email', sortable: true },
    { label: 'Phone', fieldName: 'Phone', type: 'phone' },
    { label: 'Status', fieldName: 'Status', type: 'text', sortable: true },
    { label: 'Source', fieldName: 'LeadSource', type: 'text', sortable: true },
    { label: 'Region', fieldName: 'Region__c', type: 'text', sortable: true },
    { label: 'Score', fieldName: 'Lead_Score__c', type: 'number', sortable: true, cellAttributes: { alignment: 'center' } },
    {
        label: 'Class', fieldName: 'Lead_Classification__c', type: 'text', sortable: true,
        cellAttributes: { class: { fieldName: 'classBadge' } }
    },
    { label: 'Owner', fieldName: 'ownerName', type: 'text', sortable: true },
    {
        type: 'action',
        typeAttributes: {
            rowActions: [
                { label: 'View Details', name: 'view' },
                { label: 'Edit Lead', name: 'edit' },
                { label: 'Recalculate Score', name: 'rescore' },
                { label: 'Check Duplicates', name: 'duplicates' }
            ]
        }
    }
];

export default class SalesPilotLeadList extends LightningElement {
    @api records = [];
    @api totalCount = 0;
    @api pageNumber = 1;
    @api pageSize = 25;
    @api isLoading = false;

    sortedBy = 'Lead_Score__c';
    sortDirection = 'desc';

    get columns() {
        return COLUMNS;
    }

    get hasRows() {
        return Array.isArray(this.records) && this.records.length > 0;
    }

    get displayRows() {
        const mapped = (this.records || []).map((r) => ({
            ...r,
            ownerName: r.Owner ? r.Owner.Name : '',
            classBadge: this.getBadgeClass(r.Lead_Classification__c)
        }));

        const field = this.sortedBy;
        const dir = this.sortDirection === 'asc' ? 1 : -1;
        return mapped.sort((a, b) => {
            const va = a[field] ?? '';
            const vb = b[field] ?? '';
            if (typeof va === 'number' && typeof vb === 'number') {
                return (va - vb) * dir;
            }
            return String(va).localeCompare(String(vb)) * dir;
        });
    }

    get totalPages() {
        return Math.max(1, Math.ceil((this.totalCount || 0) / (this.pageSize || 25)));
    }

    get isFirstPage() {
        return this.pageNumber <= 1;
    }

    get isLastPage() {
        return this.pageNumber >= this.totalPages;
    }

    get startItem() {
        if (!this.totalCount) return 0;
        return (this.pageNumber - 1) * this.pageSize + 1;
    }

    get endItem() {
        return Math.min(this.pageNumber * this.pageSize, this.totalCount || 0);
    }

    getBadgeClass(cls) {
        if (cls === 'Hot') return 'slds-text-color_error slds-text-title_bold';
        if (cls === 'Warm') return 'slds-text-title_bold';
        return 'slds-text-color_weak';
    }

    handleSort(event) {
        this.sortedBy = event.detail.fieldName;
        this.sortDirection = event.detail.sortDirection;
    }

    handleRowAction(event) {
        const actionName = event.detail.action.name;
        const row = event.detail.row;
        this.dispatchEvent(
            new CustomEvent('leadaction', {
                detail: { action: actionName, leadId: row.Id, record: row }
            })
        );
    }

    handlePrev() {
        if (!this.isFirstPage) {
            this.dispatchEvent(new CustomEvent('pagechange', { detail: { pageNumber: this.pageNumber - 1 } }));
        }
    }

    handleNext() {
        if (!this.isLastPage) {
            this.dispatchEvent(new CustomEvent('pagechange', { detail: { pageNumber: this.pageNumber + 1 } }));
        }
    }
}
