import { LightningElement, api } from 'lwc';

export default class SalesPilotAIChatWindow extends LightningElement {
    @api messages = [];
    @api isBusy = false;

    _lastCount = 0;

    get isEmpty() {
        return !this.messages || this.messages.length === 0;
    }

    renderedCallback() {
        const currentCount = (this.messages ? this.messages.length : 0) + (this.isBusy ? 1 : 0);
        if (currentCount !== this._lastCount) {
            this._lastCount = currentCount;
            const container = this.template.querySelector('[data-id="scrollContainer"]');
            if (container) {
                container.scrollTop = container.scrollHeight;
            }
        }
    }

    handleRetry(event) {
        this.dispatchEvent(new CustomEvent('retry', { detail: event.detail }));
    }
}
