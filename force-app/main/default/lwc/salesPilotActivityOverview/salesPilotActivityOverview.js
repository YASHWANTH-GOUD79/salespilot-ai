import { LightningElement, api } from 'lwc';

const safeNum = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));

export default class SalesPilotActivityOverview extends LightningElement {
    @api repPerformance;

    get rows() {
        const list = Array.isArray(this.repPerformance) ? this.repPerformance : [];
        return list.map((r, idx) => ({
            key: r.ownerId || `rep-${idx}`,
            repName: r.repName || 'Unassigned',
            leadsOwned: safeNum(r.leadsOwned),
            conversionRate: safeNum(r.conversionRate).toFixed(1),
            openOpportunities: safeNum(r.openOpportunities),
            pipelineAmount: safeNum(r.pipelineAmount),
            wonRevenue: safeNum(r.wonRevenue),
            completedFollowUps: safeNum(r.completedFollowUps),
            overdueFollowUps: safeNum(r.overdueFollowUps)
        }));
    }

    get repCount() {
        return this.rows.length;
    }

    get hasReps() {
        return this.rows.length > 0;
    }
}
