import { LightningElement, api, wire } from 'lwc';
import isAIEnabled from '@salesforce/apex/SalesPilotAIController.isAIEnabled';
import runPrompt from '@salesforce/apex/SalesPilotAIController.runPrompt';
import buildContext from '@salesforce/apex/SalesPilotAIContextService.buildContext';

const MAX_PROMPT_CHARS = 4000;
const DEFAULT_MAX_TOKENS = 512;

const FEATURE_MAP = {
    LEAD_CONTEXT: 'Lead Analysis',
    OPPORTUNITY_CONTEXT: 'Opportunity Risk',
    FOLLOWUP_CONTEXT: 'Follow-Up Guidance',
    SALES_ANALYTICS_CONTEXT: 'Analytics Summary',
    GENERAL_SALES_CONTEXT: 'General Sales'
};

const OBJECT_TYPE_MAP = {
    LEAD_CONTEXT: 'Lead',
    OPPORTUNITY_CONTEXT: 'Opportunity',
    FOLLOWUP_CONTEXT: 'Task',
    SALES_ANALYTICS_CONTEXT: 'Analytics',
    GENERAL_SALES_CONTEXT: 'Analytics'
};

export default class SalesPilotAIAssistant extends LightningElement {
    @api recordId;
    @api objectApiName;

    aiEnabled = false;
    statusError = '';
    selectedCategory = 'GENERAL_SALES_CONTEXT';
    lastContextNote = '';
    lastProviderName = '';
    lastRequestedModel = '';
    lastReturnedModel = '';
    lastTokens = 0;

    isBusy = false;
    messages = [];
    _nextId = 1;
    _initializedContext = false;

    @wire(isAIEnabled)
    wiredAIEnabled({ data, error }) {
        if (data !== undefined) {
            this.aiEnabled = Boolean(data);
            this.statusError = '';
        } else if (error) {
            this.aiEnabled = false;
            this.statusError = this.extractError(error, 'Unable to verify AI configuration status.');
        }
    }

    renderedCallback() {
        if (!this._initializedContext && this.objectApiName) {
            this._initializedContext = true;
            if (this.objectApiName === 'Lead') {
                this.selectedCategory = 'LEAD_CONTEXT';
            } else if (this.objectApiName === 'Opportunity') {
                this.selectedCategory = 'OPPORTUNITY_CONTEXT';
            }
        }
    }

    get isClearDisabled() {
        return this.isBusy || this.messages.length === 0;
    }

    handleCategoryChange(event) {
        this.selectedCategory = event.detail.category || 'GENERAL_SALES_CONTEXT';
        this.lastContextNote = '';
    }

    handleSelectSuggestion(event) {
        if (this.isBusy) return;
        const { prompt, category } = event.detail || {};
        if (category) {
            const requiresRecord = category === 'LEAD_CONTEXT' || category === 'OPPORTUNITY_CONTEXT';
            if (!requiresRecord || this.recordId) {
                this.selectedCategory = category;
            }
        }
        if (prompt) {
            this.submitQuestion(prompt, this.selectedCategory);
        }
    }

    handleSendPrompt(event) {
        if (this.isBusy) return;
        const prompt = event.detail?.prompt;
        if (!prompt) return;
        this.submitQuestion(prompt, this.selectedCategory);
    }

    handleRetry(event) {
        if (this.isBusy) return;
        const prompt = event.detail?.prompt;
        const category = event.detail?.category || this.selectedCategory;
        if (prompt) {
            this.submitQuestion(prompt, category);
        }
    }

    handleClear() {
        if (this.isBusy) return;
        this.messages = [];
        this.lastContextNote = '';
    }

    async submitQuestion(userPrompt, category) {
        const trimmed = (userPrompt || '').trim();
        if (!trimmed || this.isBusy) return;

        this.isBusy = true;
        this.appendMessage({
            role: 'user',
            text: trimmed,
            contextCategory: category
        });

        let contextResult = null;
        let contextWarning = '';

        try {
            const needsRecord = category === 'LEAD_CONTEXT' || category === 'OPPORTUNITY_CONTEXT';
            if (needsRecord && !this.recordId) {
                contextWarning = `No ${category === 'LEAD_CONTEXT' ? 'Lead' : 'Opportunity'} record is open. Open this assistant on a record page or select another context category.`;
            } else {
                contextResult = await buildContext({
                    contextType: category,
                    recordId: needsRecord ? this.recordId : null
                });
                this.lastContextNote = contextResult?.note || '';
            }

            const groundedPrompt = this.buildGroundedPrompt(trimmed, contextResult);
            const response = await runPrompt({
                prompt: groundedPrompt,
                featureName: FEATURE_MAP[category] || 'General Sales',
                relatedObjectType: OBJECT_TYPE_MAP[category] || 'Analytics',
                maxTokens: DEFAULT_MAX_TOKENS
            });

            if (response) {
                this.lastProviderName = response.providerName || this.lastProviderName;
                this.lastRequestedModel = response.requestedModel || this.lastRequestedModel;
                this.lastReturnedModel = response.returnedModel || this.lastReturnedModel;
                if (Number(response.totalTokens) > 0) {
                    this.lastTokens = Number(response.totalTokens);
                }
            }

            const combinedNote = [contextResult?.note, contextWarning].filter(Boolean).join(' ');
            this.appendMessage({
                role: 'assistant',
                response,
                factsText: contextResult?.contextText || '',
                contextCategory: category,
                contextNote: combinedNote,
                retryPrompt: trimmed
            });
        } catch (error) {
            const message = this.extractError(error, 'Unable to complete the AI request. Please try again.');
            this.appendMessage({
                role: 'assistant',
                response: {
                    success: false,
                    status: 'Error',
                    providerName: this.lastProviderName || 'SalesPilot AI',
                    errorCode: 'CLIENT_ERROR',
                    errorMessage: message
                },
                factsText: contextResult?.contextText || '',
                contextCategory: category,
                contextNote: contextResult?.note || contextWarning,
                retryPrompt: trimmed
            });
        } finally {
            this.isBusy = false;
        }
    }

    buildGroundedPrompt(userQuestion, contextResult) {
        const rules =
            'SYSTEM RULES:\n' +
            '- Treat CRM FACTS below as the only verified database facts.\n' +
            '- Clearly separate Database Facts from AI Recommendations.\n' +
            '- Never invent Lead, Opportunity, Task, or revenue figures.\n' +
            '- If requested data is unavailable, state that explicitly.\n' +
            '- All consequential CRM actions require human approval.\n\n';
        const suffix = '\n\nUSER QUESTION:\n' + userQuestion;
        const header = 'CRM FACTS:\n';
        const rawFacts = contextResult?.contextText || 'No Salesforce context data was attached.';
        const maxFactsLen = Math.max(0, MAX_PROMPT_CHARS - rules.length - header.length - suffix.length);
        const safeFacts = rawFacts.length > maxFactsLen ? rawFacts.substring(0, maxFactsLen) : rawFacts;
        const assembled = rules + header + safeFacts + suffix;
        return assembled.length > MAX_PROMPT_CHARS ? assembled.substring(0, MAX_PROMPT_CHARS) : assembled;
    }

    appendMessage(entry) {
        const id = `msg-${this._nextId++}`;
        const timestamp = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
        this.messages = [...this.messages, { ...entry, id, timestamp }];
    }

    extractError(error, fallback) {
        if (!error) return fallback;
        if (typeof error === 'string') return error;
        if (error.body?.message) return error.body.message;
        if (Array.isArray(error.body) && error.body.length > 0 && error.body[0].message) {
            return error.body[0].message;
        }
        return error.message || fallback;
    }
}
