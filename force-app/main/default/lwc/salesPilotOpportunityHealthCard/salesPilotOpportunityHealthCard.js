import { LightningElement, api } from 'lwc';

const CIRC = 2 * Math.PI * 38;

export default class SalesPilotOpportunityHealthCard extends LightningElement {
    @api opportunity;
    @api isBusy = false;

    get score() {
        const val = this.opportunity?.Deal_Health_Score__c;
        return val === null || val === undefined ? 0 : Math.min(100, Math.max(0, Number(val)));
    }

    get health() {
        return this.opportunity?.Deal_Health__c || 'Healthy';
    }

    get riskSummary() {
        return this.opportunity?.Risk_Summary__c || '';
    }

    get originatingLeadScore() {
        return this.opportunity?.Originating_Lead_Score__c ?? null;
    }

    get ariaLabel() {
        return `Deal health score ${this.score} out of 100, status ${this.health}`;
    }

    get ringStyle() {
        const offset = CIRC - (this.score / 100) * CIRC;
        return `stroke-dasharray: ${CIRC}; stroke-dashoffset: ${offset};`;
    }

    get ringClass() {
        if (this.health === 'Critical') return 'ring-fill ring-crit';
        if (this.health === 'At Risk') return 'ring-fill ring-risk';
        return 'ring-fill ring-ok';
    }

    get badgeClass() {
        if (this.health === 'Critical') return 'h-badge h-crit';
        if (this.health === 'At Risk') return 'h-badge h-risk';
        return 'h-badge h-ok';
    }

    handleRecalculate() {
        this.dispatchEvent(
            new CustomEvent('recalculate', {
                detail: { opportunityId: this.opportunity?.Id }
            })
        );
    }
}
