import { LightningElement, api } from 'lwc';

export default class SalesPilotLeadActivityTimeline extends LightningElement {
    @api interactions = [];
    @api insights = [];

    get interactionCount() {
        return Array.isArray(this.interactions) ? this.interactions.length : 0;
    }

    get hasInteractions() {
        return this.interactionCount > 0;
    }

    get interactionRows() {
        return (this.interactions || []).map((i) => ({
            ...i,
            outcomeLabel: i.Outcome__c || 'N/A',
            sentimentLabel: i.Sentiment__c || 'N/A'
        }));
    }

    get insightCount() {
        return Array.isArray(this.insights) ? this.insights.length : 0;
    }

    get hasInsights() {
        return this.insightCount > 0;
    }

    get insightRows() {
        return (this.insights || []).map((ins) => ({
            ...ins,
            isPendingReview: ins.Approval_Status__c === 'Pending Review'
        }));
    }

    handleApproval(event) {
        const insightId = event.currentTarget.dataset.id;
        const status = event.currentTarget.dataset.status;
        this.dispatchEvent(
            new CustomEvent('insightapproval', {
                detail: { insightId, approvalStatus: status }
            })
        );
    }
}
