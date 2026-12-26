import { LightningElement, api } from 'lwc';

const safeNum = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));

export default class SalesPilotKpiCards extends LightningElement {
    @api leads;
    @api opportunities;
    @api followUps;

    get leadCards() {
        const l = this.leads || {};
        return [
            {
                key: 'totalLeads', label: 'Total Leads', value: safeNum(l.totalLeads),
                sublabel: `${safeNum(l.hotLeads)} Hot • ${safeNum(l.warmLeads)} Warm`,
                icon: 'standard:lead', cssClass: 'kpi-card accent-blue',
                ariaLabel: `Total Leads: ${safeNum(l.totalLeads)}`
            },
            {
                key: 'newLeads', label: 'New Leads', value: safeNum(l.newLeadsInRange),
                sublabel: 'Created in selected range',
                icon: 'utility:new', cssClass: 'kpi-card accent-sky',
                ariaLabel: `New Leads: ${safeNum(l.newLeadsInRange)}`
            },
            {
                key: 'convertedLeads', label: 'Converted Leads', value: safeNum(l.convertedLeads),
                sublabel: 'Qualified & converted',
                icon: 'utility:success', cssClass: 'kpi-card accent-emerald',
                ariaLabel: `Converted Leads: ${safeNum(l.convertedLeads)}`
            },
            {
                key: 'conversionRate', label: 'Conversion Rate', value: safeNum(l.conversionRate),
                isPercent: true, sublabel: 'Converted / Total Leads',
                icon: 'utility:trending', cssClass: 'kpi-card accent-indigo',
                ariaLabel: `Lead Conversion Rate: ${safeNum(l.conversionRate)} percent`
            }
        ];
    }

    get opportunityCards() {
        const o = this.opportunities || {};
        return [
            {
                key: 'openOpps', label: 'Open Opportunities', value: safeNum(o.openOpportunities),
                sublabel: `${safeNum(o.overdueOpportunities)} overdue close dates`,
                icon: 'standard:opportunity', cssClass: 'kpi-card accent-blue',
                ariaLabel: `Open Opportunities: ${safeNum(o.openOpportunities)}`
            },
            {
                key: 'pipelineRev', label: 'Pipeline Revenue', value: safeNum(o.pipelineRevenue),
                isCurrency: true, sublabel: 'Open deals total value',
                icon: 'utility:moneybag', cssClass: 'kpi-card accent-sky',
                ariaLabel: `Pipeline Revenue: ${safeNum(o.pipelineRevenue)}`
            },
            {
                key: 'weightedRev', label: 'Weighted Pipeline', value: safeNum(o.weightedPipelineRevenue),
                isCurrency: true, sublabel: 'Amount × Probability',
                icon: 'utility:chart', cssClass: 'kpi-card accent-indigo',
                ariaLabel: `Weighted Pipeline: ${safeNum(o.weightedPipelineRevenue)}`
            },
            {
                key: 'wonRev', label: 'Won Revenue', value: safeNum(o.closedWonRevenue),
                isCurrency: true, sublabel: `Win Rate: ${safeNum(o.winRate)}%`,
                icon: 'utility:trophy', cssClass: 'kpi-card accent-emerald',
                ariaLabel: `Closed Won Revenue: ${safeNum(o.closedWonRevenue)}`
            }
        ];
    }

    get followUpCards() {
        const f = this.followUps || {};
        return [
            {
                key: 'openFu', label: 'Open Follow-Ups', value: safeNum(f.openTasks),
                sublabel: 'Active SalesPilot tasks',
                icon: 'standard:task', cssClass: 'kpi-card accent-blue',
                ariaLabel: `Open Follow-Ups: ${safeNum(f.openTasks)}`
            },
            {
                key: 'overdueFu', label: 'Overdue Follow-Ups', value: safeNum(f.overdueTasks),
                sublabel: `${safeNum(f.escalatedLeads)} escalated Leads`,
                icon: 'utility:warning', cssClass: 'kpi-card accent-amber',
                ariaLabel: `Overdue Follow-Ups: ${safeNum(f.overdueTasks)}`
            },
            {
                key: 'completedFu', label: 'Completed Follow-Ups', value: safeNum(f.completedTasks),
                sublabel: 'Closed SalesPilot tasks',
                icon: 'utility:check', cssClass: 'kpi-card accent-emerald',
                ariaLabel: `Completed Follow-Ups: ${safeNum(f.completedTasks)}`
            },
            {
                key: 'completionRate', label: 'Completion Rate', value: safeNum(f.completionRate),
                isPercent: true, sublabel: 'Completed / Total Follow-Ups',
                icon: 'utility:metrics', cssClass: 'kpi-card accent-indigo',
                ariaLabel: `Follow-Up Completion Rate: ${safeNum(f.completionRate)} percent`
            }
        ];
    }
}
