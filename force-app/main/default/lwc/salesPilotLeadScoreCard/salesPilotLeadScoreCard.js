import { LightningElement, api } from 'lwc';

const CIRC = 2 * Math.PI * 38;

export default class SalesPilotLeadScoreCard extends LightningElement {
    @api leadRecord;
    @api isBusy = false;

    get score() {
        const val = this.leadRecord?.Lead_Score__c;
        return val === null || val === undefined ? 0 : Math.min(100, Math.max(0, Number(val)));
    }

    get classification() {
        return this.leadRecord?.Lead_Classification__c || 'Unscored';
    }

    get budgetFit() {
        return this.leadRecord?.Budget_Fit__c || 'Unknown';
    }

    get customerInterest() {
        return this.leadRecord?.Customer_Interest__c || 'None';
    }

    get purchaseTimeline() {
        return this.leadRecord?.Purchase_Timeline__c || 'Unknown';
    }

    get engagementCount() {
        const val = this.leadRecord?.Engagement_Count__c;
        return val === null || val === undefined ? 0 : val;
    }

    get explanation() {
        return this.leadRecord?.Score_Explanation__c || '';
    }

    get recommendation() {
        return this.leadRecord?.Priority_Recommendation__c || '';
    }

    get scoreAriaLabel() {
        return `Lead score ${this.score} out of 100, classified ${this.classification}`;
    }

    get ringStyle() {
        const offset = CIRC - (this.score / 100) * CIRC;
        return `stroke-dasharray: ${CIRC}; stroke-dashoffset: ${offset};`;
    }

    get ringClass() {
        if (this.classification === 'Hot') return 'ring-fill ring-hot';
        if (this.classification === 'Warm') return 'ring-fill ring-warm';
        if (this.classification === 'Cold') return 'ring-fill ring-cold';
        return 'ring-fill ring-slate';
    }

    get badgeClass() {
        if (this.classification === 'Hot') return 'cls-badge badge-hot';
        if (this.classification === 'Warm') return 'cls-badge badge-warm';
        if (this.classification === 'Cold') return 'cls-badge badge-cold';
        return 'cls-badge badge-slate';
    }

    handleRecalculate() {
        this.dispatchEvent(
            new CustomEvent('recalculate', {
                detail: { leadId: this.leadRecord?.Id }
            })
        );
    }
}
