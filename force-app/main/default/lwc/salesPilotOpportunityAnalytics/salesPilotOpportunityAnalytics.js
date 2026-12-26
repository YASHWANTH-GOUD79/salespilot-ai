import { LightningElement, api } from 'lwc';

const safeNum = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));

export default class SalesPilotOpportunityAnalytics extends LightningElement {
    @api opportunities;

    get openCount() {
        return safeNum(this.opportunities?.openOpportunities);
    }

    get avgAmount() {
        return safeNum(this.opportunities?.averageOpportunityAmount);
    }

    get closedLostRevenue() {
        return safeNum(this.opportunities?.closedLostRevenue);
    }

    get hasData() {
        const o = this.opportunities || {};
        return safeNum(o.openOpportunities) + safeNum(o.wonCount) + safeNum(o.lostCount) > 0;
    }

    get healthRows() {
        const byHealth = this.opportunities?.byDealHealth || {};
        const total = this.openCount || 1;
        const defs = [
            { label: 'Healthy', fillClass: 'bar-fill fill-emerald' },
            { label: 'At Risk', fillClass: 'bar-fill fill-amber' },
            { label: 'Critical', fillClass: 'bar-fill fill-red' }
        ];
        return defs.map((d) => {
            const count = safeNum(byHealth[d.label]);
            const pct = this.openCount > 0 ? Math.round((count / total) * 100) : 0;
            return { ...d, count, percent: pct, style: `width: ${pct}%;` };
        });
    }

    get stageRows() {
        const stages = this.opportunities?.byStage || [];
        const maxCount = stages.reduce((m, s) => Math.max(m, safeNum(s.dealCount)), 1);
        return stages
            .map((s) => {
                const count = safeNum(s.dealCount);
                const pct = Math.round((count / maxCount) * 100);
                return {
                    stageName: s.stageName || 'Unspecified',
                    dealCount: count,
                    totalAmount: safeNum(s.totalAmount),
                    style: `width: ${pct}%;`
                };
            })
            .sort((a, b) => b.totalAmount - a.totalAmount);
    }
}
