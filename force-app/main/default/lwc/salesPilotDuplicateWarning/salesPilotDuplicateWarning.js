import { LightningElement, api } from 'lwc';

export default class SalesPilotDuplicateWarning extends LightningElement {
    @api matches = [];

    get hasMatches() {
        return Array.isArray(this.matches) && this.matches.length > 0;
    }

    get matchRows() {
        return (this.matches || []).map((m, idx) => ({
            key: `${m.matchedLeadId || 'batch'}-${idx}`,
            matchedLeadId: m.matchedLeadId,
            matchReason: m.matchReason || 'Potential duplicate match'
        }));
    }

    handleOpenMatch(event) {
        const matchedId = event.currentTarget.dataset.id;
        if (matchedId) {
            this.dispatchEvent(
                new CustomEvent('openlead', { detail: { leadId: matchedId } })
            );
        }
    }
}
