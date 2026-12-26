import { LightningElement, api } from 'lwc';

export default class SalesPilotAIMessage extends LightningElement {
    @api message;
    @api isBusy = false;

    get isUser() {
        return this.message?.role === 'user';
    }

    get rowClass() {
        return this.isUser ? 'msg-row msg-user' : 'msg-row msg-assistant';
    }

    handleRetry() {
        this.dispatchEvent(new CustomEvent('retry', {
            detail: {
                prompt: this.message?.retryPrompt,
                category: this.message?.contextCategory
            }
        }));
    }
}
