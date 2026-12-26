import { LightningElement, api } from 'lwc';

const n = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));

export default class SalesPilotRepCharts extends LightningElement {
    @api reps = [];

    buildChart(key, title, field, fillClass, opts = {}) {
        const list = Array.isArray(this.reps) ? this.reps.slice(0, 8) : [];
        const maxVal = list.reduce((m, r) => Math.max(m, n(r[field])), 0);
        const rows = list.map((r, i) => {
            const val = n(r[field]);
            const pct = opts.isPercent ? Math.min(100, Math.round(val)) : maxVal > 0 ? Math.round((val / maxVal) * 100) : 0;
            return {
                key: `${key}-${r.ownerId || i}`,
                name: r.repName || 'Unassigned',
                value: opts.isPercent ? val.toFixed(1) : val,
                pct,
                style: `width: ${pct}%;`
            };
        });
        return { key, title, fillClass, isCurrency: !!opts.isCurrency, isPercent: !!opts.isPercent, rows, hasData: rows.length > 0 && maxVal > 0 };
    }

    get chartConfigs() {
        return [
            this.buildChart('leads', 'Leads by Representative', 'leadsOwned', 'bar-fill f-blue'),
            this.buildChart('conv', 'Lead Conversion Rate (%)', 'conversionRate', 'bar-fill f-indigo', { isPercent: true }),
            this.buildChart('pipe', 'Pipeline Revenue Comparison', 'pipelineAmount', 'bar-fill f-sky', { isCurrency: true }),
            this.buildChart('won', 'Closed Won Revenue Comparison', 'wonRevenue', 'bar-fill f-green', { isCurrency: true }),
            this.buildChart('done', 'Completed Follow-Ups', 'completedFollowUps', 'bar-fill f-green'),
            this.buildChart('overdue', 'Overdue Follow-Ups', 'overdueFollowUps', 'bar-fill f-amber')
        ];
    }
}
