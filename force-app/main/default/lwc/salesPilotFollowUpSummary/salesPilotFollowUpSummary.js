import { LightningElement, api } from 'lwc';

const safe = (v) => (v === null || v === undefined ? 0 : Number(v));

export default class SalesPilotFollowUpSummary extends LightningElement {
    @api summary;

    get cards() {
        const s = this.summary || {};
        return [
            { key: 'open', label: 'Open', value: safe(s.openCount), cssClass: 'kpi-card a-blue' },
            { key: 'overdue', label: 'Overdue', value: safe(s.overdueCount), cssClass: 'kpi-card a-amber' },
            { key: 'completed', label: 'Completed', value: safe(s.completedCount), cssClass: 'kpi-card a-green' },
            { key: 'escalated', label: 'Escalated', value: safe(s.escalatedCount), cssClass: 'kpi-card a-red' },
            { key: 'hot', label: 'Hot', value: safe(s.hotCount), cssClass: 'kpi-card a-red' },
            { key: 'warm', label: 'Warm', value: safe(s.warmCount), cssClass: 'kpi-card a-amber' },
            { key: 'cold', label: 'Cold', value: safe(s.coldCount), cssClass: 'kpi-card a-sky' }
        ];
    }
}
