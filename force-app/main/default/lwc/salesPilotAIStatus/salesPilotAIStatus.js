import { LightningElement, api } from 'lwc';

export default class SalesPilotAIStatus extends LightningElement {
    @api isEnabled = false;
    @api providerName = '';
    @api requestedModel = '';
    @api returnedModel = '';
    @api lastTokens = 0;

    get statusLabel() {
        return this.isEnabled ? 'External AI Enabled' : 'External AI Disabled (Safe Mode)';
    }

    get dotClass() {
        return this.isEnabled ? 'dot dot-on' : 'dot dot-off';
    }

    get providerDisplay() {
        return this.providerName || (this.isEnabled ? 'Configured' : 'RuleFallback');
    }

    get modelDisplay() {
        if (this.returnedModel && this.returnedModel !== this.requestedModel) {
            return `${this.requestedModel} (${this.returnedModel})`;
        }
        return this.requestedModel || this.returnedModel || '';
    }

    get hasLastTokens() {
        return Number(this.lastTokens) > 0;
    }
}
