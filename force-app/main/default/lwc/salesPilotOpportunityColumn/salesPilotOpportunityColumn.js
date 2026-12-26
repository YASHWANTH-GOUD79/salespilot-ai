import { LightningElement, api } from 'lwc';

export default class SalesPilotOpportunityColumn extends LightningElement {
    @api stageName = '';
    @api opportunities = [];
    @api totalAmount = 0;
    @api weightedAmount = 0;

    isDragOver = false;

    get dealCount() {
        return Array.isArray(this.opportunities) ? this.opportunities.length : 0;
    }

    get hasDeals() {
        return this.dealCount > 0;
    }

    get columnClass() {
        return this.isDragOver ? 'kanban-col drag-over' : 'kanban-col';
    }

    handleDragOver(event) {
        event.preventDefault();
        event.dataTransfer.dropEffect = 'move';
        this.isDragOver = true;
    }

    handleDragLeave() {
        this.isDragOver = false;
    }

    handleDrop(event) {
        event.preventDefault();
        this.isDragOver = false;
        const opportunityId = event.dataTransfer.getData('text/plain');
        if (opportunityId && this.stageName) {
            this.dispatchEvent(
                new CustomEvent('stagechange', {
                    detail: { opportunityId, targetStage: this.stageName },
                    bubbles: true,
                    composed: true
                })
            );
        }
    }
}
