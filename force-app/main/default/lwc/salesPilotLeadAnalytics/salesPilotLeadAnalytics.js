import { LightningElement, api } from 'lwc';

const safeNum = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));

export default class SalesPilotLeadAnalytics extends LightningElement {
    @api leads;

    get totalLeads() {
        return safeNum(this.leads?.totalLeads);
    }

    get hasData() {
        return this.totalLeads > 0;
    }

    get classificationRows() {
        const l = this.leads || {};
        const total = this.totalLeads || 1;
        const items = [
            { label: 'Hot', count: safeNum(l.hotLeads), fillClass: 'bar-fill fill-hot' },
            { label: 'Warm', count: safeNum(l.warmLeads), fillClass: 'bar-fill fill-warm' },
            { label: 'Cold', count: safeNum(l.coldLeads), fillClass: 'bar-fill fill-cold' },
            { label: 'Unscored', count: safeNum(l.unscoredLeads), fillClass: 'bar-fill fill-slate' }
        ];
        return items.map((item) => {
            const pct = Math.round((item.count / total) * 100);
            return {
                ...item,
                percent: pct,
                style: `width: ${pct}%;`,
                ariaLabel: `${item.label}: ${item.count} leads (${pct}%)`
            };
        });
    }

    get sourceRows() {
        const bySource = this.leads?.bySource || {};
        const total = this.totalLeads || 1;
        return Object.keys(bySource)
            .map((key) => {
                const count = safeNum(bySource[key]);
                const pct = Math.round((count / total) * 100);
                return { label: key, count, percent: pct, style: `width: ${pct}%;` };
            })
            .sort((a, b) => b.count - a.count)
            .slice(0, 6);
    }

    get hasSources() {
        return this.sourceRows.length > 0;
    }
}
