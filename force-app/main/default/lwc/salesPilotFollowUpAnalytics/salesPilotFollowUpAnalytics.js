import { LightningElement, api } from 'lwc';

const safeNum = (v) => (v === null || v === undefined || Number.isNaN(Number(v)) ? 0 : Number(v));
const CIRCUMFERENCE = 2 * Math.PI * 46;

export default class SalesPilotFollowUpAnalytics extends LightningElement {
    @api followUps;

    get completionRate() {
        return Math.round(safeNum(this.followUps?.completionRate));
    }

    get hasData() {
        const f = this.followUps || {};
        return safeNum(f.openTasks) + safeNum(f.completedTasks) + safeNum(f.escalatedLeads) > 0;
    }

    get ringAriaLabel() {
        return `Follow-up completion rate ${this.completionRate} percent`;
    }

    get ringStyle() {
        const pct = Math.min(100, Math.max(0, this.completionRate));
        const offset = CIRCUMFERENCE - (pct / 100) * CIRCUMFERENCE;
        return `stroke-dasharray: ${CIRCUMFERENCE}; stroke-dashoffset: ${offset};`;
    }

    get statusRows() {
        const f = this.followUps || {};
        return [
            { label: 'Open', count: safeNum(f.openTasks), dotClass: 'dot dot-blue' },
            { label: 'Completed', count: safeNum(f.completedTasks), dotClass: 'dot dot-emerald' },
            { label: 'Overdue', count: safeNum(f.overdueTasks), dotClass: 'dot dot-amber' },
            { label: 'Escalated Leads', count: safeNum(f.escalatedLeads), dotClass: 'dot dot-red' }
        ];
    }

    get priorityRows() {
        const bp = this.followUps?.byPriority || {};
        return Object.keys(bp).map((k) => ({ label: k, count: safeNum(bp[k]) }));
    }

    get hasPriorities() {
        return this.priorityRows.length > 0;
    }
}
