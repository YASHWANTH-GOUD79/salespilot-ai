import { LightningElement, api } from 'lwc';

const RETRYABLE_CODES = new Set([
    'HTTP_500',
    'HTTP_502',
    'HTTP_503',
    'HTTP_504',
    'TIMEOUT',
    'NETWORK_ERROR',
    'EMPTY_CONTENT'
]);

export default class SalesPilotAIResponseCard extends LightningElement {
    @api response;
    @api factsText = '';
    @api contextCategory = 'GENERAL_SALES_CONTEXT';
    @api contextNote = '';
    @api isBusy = false;

    get statusText() {
        return this.response?.status || (this.response?.success ? 'Success' : 'Notice');
    }

    get statusBadgeClass() {
        if (this.response?.success) {
            return 'status-pill status-ok';
        }
        const status = (this.response?.status || '').toLowerCase();
        if (status.includes('disabled') || status.includes('rate')) {
            return 'status-pill status-warn';
        }
        return 'status-pill status-err';
    }

    get hasFacts() {
        return Boolean(this.factsText && this.factsText.trim());
    }

    get content() {
        return this.response?.content || '';
    }

    get hasContent() {
        return Boolean(this.content && this.content.trim());
    }

    get warningMessage() {
        if (!this.response) {
            return 'No response payload was received from the server.';
        }
        if (!this.response.success) {
            return this.response.errorMessage || 'The AI request could not be completed.';
        }
        if (this.response.finishReason === 'length') {
            return 'The response reached the token limit and may be truncated.';
        }
        if (!this.hasContent) {
            return 'The provider returned an empty response.';
        }
        return '';
    }

    get hasWarnings() {
        return Boolean(this.warningMessage);
    }

    get providerName() {
        return this.response?.providerName || '';
    }

    get modelDisplay() {
        const req = this.response?.requestedModel;
        const ret = this.response?.returnedModel;
        if (ret && req && ret !== req) {
            return `${req} (${ret})`;
        }
        return ret || req || '';
    }

    get hasTokens() {
        return Number(this.response?.totalTokens) > 0;
    }

    get totalTokens() {
        return this.response?.totalTokens || 0;
    }

    get hasLatency() {
        return Number(this.response?.latencyMs) > 0;
    }

    get latencyMs() {
        return this.response?.latencyMs || 0;
    }

    get canRetry() {
        if (!this.response || this.response.success) {
            return false;
        }
        const code = (this.response.errorCode || '').toUpperCase();
        const http = Number(this.response.httpStatusCode) || 0;
        return RETRYABLE_CODES.has(code) || http >= 500;
    }

    handleRetry() {
        if (this.isBusy) return;
        this.dispatchEvent(new CustomEvent('retry'));
    }
}
