import { LightningElement, api } from 'lwc';

const n = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));

const COLUMNS = [
    {
        label: 'Representative', fieldName: 'repName', type: 'button', sortable: true,
        typeAttributes: { label: { fieldName: 'repName' }, name: 'view', variant: 'base' }
    },
    { label: 'Leads', fieldName: 'leadsOwned', type: 'number', sortable: true },
    { label: 'Converted', fieldName: 'convertedLeads', type: 'number', sortable: true },
    { label: 'Conv. %', fieldName: 'conversionRate', type: 'percent', sortable: true, typeAttributes: { maximumFractionDigits: 1 } },
    { label: 'Open Opps', fieldName: 'openOpportunities', type: 'number', sortable: true },
    { label: 'Pipeline', fieldName: 'pipelineAmount', type: 'currency', sortable: true, typeAttributes: { maximumFractionDigits: 0 } },
    { label: 'Won Revenue', fieldName: 'wonRevenue', type: 'currency', sortable: true, typeAttributes: { maximumFractionDigits: 0 } },
    { label: 'Done FU', fieldName: 'completedFollowUps', type: 'number', sortable: true },
    { label: 'Overdue FU', fieldName: 'overdueFollowUps', type: 'number', sortable: true }
];

export default class SalesPilotRepLeaderboard extends LightningElement {
    @api reps = [];

    sortedBy = 'wonRevenue';
    sortDirection = 'desc';

    get columns() { return COLUMNS; }
    get hasReps() { return Array.isArray(this.reps) && this.reps.length > 0; }

    get sortedRows() {
        const mapped = (this.reps || []).map((r, i) => ({
            ...r,
            rowKey: r.ownerId || `rep-${i}`,
            repName: r.repName || 'Unassigned',
            leadsOwned: n(r.leadsOwned),
            convertedLeads: n(r.convertedLeads),
            conversionRate: n(r.conversionRate) / 100,
            openOpportunities: n(r.openOpportunities),
            pipelineAmount: n(r.pipelineAmount),
            wonRevenue: n(r.wonRevenue),
            completedFollowUps: n(r.completedFollowUps),
            overdueFollowUps: n(r.overdueFollowUps)
        }));

        const field = this.sortedBy;
        const dir = this.sortDirection === 'asc' ? 1 : -1;
        return mapped.sort((a, b) => {
            const va = a[field] ?? 0;
            const vb = b[field] ?? 0;
            if (typeof va === 'number' && typeof vb === 'number') return (va - vb) * dir;
            return String(va).localeCompare(String(vb)) * dir;
        });
    }

    handleSort(event) {
        this.sortedBy = event.detail.fieldName;
        this.sortDirection = event.detail.sortDirection;
    }

    handleRowAction(event) {
        if (event.detail.action.name === 'view') {
            const row = event.detail.row;
            const original = (this.reps || []).find((r) => r.ownerId === row.ownerId) || row;
            this.dispatchEvent(new CustomEvent('selectrep', { detail: { rep: original }, bubbles: true, composed: true }));
        }
    }
}
