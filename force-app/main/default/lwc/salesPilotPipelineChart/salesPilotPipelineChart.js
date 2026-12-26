import { LightningElement, api } from 'lwc';

const safeNum = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));

export default class SalesPilotPipelineChart extends LightningElement {
    @api opportunities;

    get pipelineRevenue() {
        return safeNum(this.opportunities?.pipelineRevenue);
    }

    get weightedRevenue() {
        return safeNum(this.opportunities?.weightedPipelineRevenue);
    }

    get wonRevenue() {
        return safeNum(this.opportunities?.closedWonRevenue);
    }

    get hasData() {
        return this.pipelineRevenue + this.weightedRevenue + this.wonRevenue > 0;
    }

    get summaryBars() {
        const maxVal = Math.max(this.pipelineRevenue, this.weightedRevenue, this.wonRevenue, 1);
        const defs = [
            { label: 'Total Open Pipeline', value: this.pipelineRevenue, fillClass: 'fill fill-open' },
            { label: 'Weighted Pipeline Forecast', value: this.weightedRevenue, fillClass: 'fill fill-weighted' },
            { label: 'Closed Won Revenue', value: this.wonRevenue, fillClass: 'fill fill-won' }
        ];
        return defs.map((d) => {
            const pct = Math.round((d.value / maxVal) * 100);
            return {
                ...d,
                percent: pct,
                style: `width: ${pct}%;`,
                ariaLabel: `${d.label}: ${d.value}`
            };
        });
    }
}
