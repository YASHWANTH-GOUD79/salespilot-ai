import { LightningElement, api } from 'lwc';

export default class SalesPilotOpportunityCard extends LightningElement {
    @api opportunity;

    get isDraggable() {
        return !this.opportunity?.IsClosed;
    }

    get accountName() {
        return this.opportunity?.Account?.Name || '';
    }

    get ownerName() {
        return this.opportunity?.Owner?.Name || 'Unassigned';
    }

    get amount() {
        return this.opportunity?.Amount ?? 0;
    }

    get probability() {
        return this.opportunity?.Probability ?? 0;
    }

    get healthLabel() {
        return this.opportunity?.Deal_Health__c || 'Healthy';
    }

    get healthScore() {
        return this.opportunity?.Deal_Health_Score__c ?? 0;
    }

    get healthClass() {
        if (this.healthLabel === 'Critical') return 'h-badge h-crit';
        if (this.healthLabel === 'At Risk') return 'h-badge h-risk';
        return 'h-badge h-ok';
    }

    get cardAriaLabel() {
        return `${this.opportunity?.Name}, ${this.amount}, ${this.healthLabel}`;
    }

    handleDragStart(event) {
        if (!this.isDraggable) {
            event.preventDefault();
            return;
        }
        event.dataTransfer.setData('text/plain', this.opportunity.Id);
        event.dataTransfer.effectAllowed = 'move';
    }

    handleSelect() {
        this.dispatchEvent(
            new CustomEvent('select', {
                detail: { opportunityId: this.opportunity?.Id },
                bubbles: true,
                composed: true
            })
        );
    }

    handleKeyDown(event) {
        if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            this.handleSelect();
        }
    }
}
