import { LightningElement, api } from 'lwc';

export default class SalesPilotAIInput extends LightningElement {
    @api isBusy = false;

    promptText = '';

    get sendLabel() {
        return this.isBusy ? 'Thinking...' : 'Send';
    }

    get isSendDisabled() {
        return this.isBusy || !this.promptText.trim();
    }

    handleInput(event) {
        this.promptText = event.target.value || '';
    }

    handleKeyDown(event) {
        if (event.key === 'Enter' && !event.shiftKey) {
            event.preventDefault();
            this.handleSend();
        }
    }

    handleSend() {
        if (this.isSendDisabled) return;
        const text = this.promptText.trim();
        this.promptText = '';
        this.dispatchEvent(new CustomEvent('sendprompt', { detail: { prompt: text } }));
    }
}
