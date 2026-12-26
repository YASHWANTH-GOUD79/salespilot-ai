import { LightningElement, api } from 'lwc';

const n = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));

export default class SalesPilotRepKpiCards extends LightningElement {
    @api leads;
    @api opportunities;
    @api followUps;

    get cards() {
        const l = this.leads || {};
        const o = this.opportunities || {};
        const f = this.followUps || {};
        return [
            { key: 'leads', label: 'Total Leads', value: n(l.totalLeads), sub: `${n(l.convertedLeads)} converted`, cssClass: 'kpi-card a-blue' },
            { key: 'conv', label: 'Lead Conversion Rate', value: n(l.conversionRate), isPercent: true, sub: 'Converted / Total Leads', cssClass: 'kpi-card a-indigo' },
            { key: 'opps', label: 'Open Opportunities', value: n(o.openOpportunities), sub: `${n(o.overdueOpportunities)} overdue`, cssClass: 'kpi-card a-sky' },
            { key: 'pipe', label: 'Pipeline Revenue', value: n(o.pipelineRevenue), isCurrency: true, sub: 'Open pipeline total', cssClass: 'kpi-card a-blue' },
            { key: 'wpipe', label: 'Weighted Pipeline', value: n(o.weightedPipelineRevenue), isCurrency: true, sub: 'Amount × Probability', cssClass: 'kpi-card a-indigo' },
            { key: 'won', label: 'Closed Won Revenue', value: n(o.closedWonRevenue), isCurrency: true, sub: `Win Rate: ${n(o.winRate)}%`, cssClass: 'kpi-card a-green' },
            { key: 'doneFu', label: 'Completed Follow-Ups', value: n(f.completedTasks), sub: `${n(f.completionRate)}% completion`, cssClass: 'kpi-card a-green' },
            { key: 'ovdFu', label: 'Overdue Follow-Ups', value: n(f.overdueTasks), sub: `${n(f.escalatedLeads)} escalated Leads`, cssClass: 'kpi-card a-amber' },
            { key: 'openFu', label: 'Open Follow-Ups', value: n(f.openTasks), sub: 'Active SalesPilot tasks', cssClass: 'kpi-card a-sky' }
        ];
    }
}
