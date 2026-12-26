import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getOpportunities from '@salesforce/apex/OpportunityController.getOpportunities';
import getOpportunityDetail from '@salesforce/apex/OpportunityController.getOpportunityDetail';
import createOpportunity from '@salesforce/apex/OpportunityController.createOpportunity';
import updateOpportunity from '@salesforce/apex/OpportunityController.updateOpportunity';
import recalculateDealHealth from '@salesforce/apex/OpportunityController.recalculateDealHealth';

const OPEN_STAGES = [
    'Prospecting',
    'Qualification',
    'Needs Analysis',
    'Value Proposition',
    'Proposal/Price Quote',
    'Negotiation/Review'
];

export default class SalesPilotOpportunityWorkspace extends LightningElement {
    allOpportunities = [];
    searchTerm = '';
    scope = 'OPEN';
    dealHealth = '';
    sortBy = 'CloseDate';
    isLoading = false;

    selectedOppId = null;
    selectedDetail = { opportunityRecord: null, interactions: [] };
    isDetailLoading = false;
    isBusy = false;

    showFormModal = false;
    editingOpp = null;
    presetStage = '';
    isSaving = false;

    errorMessage = '';

    connectedCallback() {
        this.loadOpportunities();
    }

    get isDetailView() {
        return !!this.selectedOppId;
    }

    async loadOpportunities() {
        this.isLoading = true;
        this.errorMessage = '';
        try {
            const openOnly = this.scope === 'OPEN' || this.scope === 'OVERDUE';
            const data = await getOpportunities({
                stageName: null,
                dealHealth: this.dealHealth || null,
                openOnly,
                maxRecords: 200
            });
            this.allOpportunities = Array.isArray(data) ? data : [];
        } catch (err) {
            this.errorMessage = this.safeMessage(err, 'Unable to load opportunities.');
            this.allOpportunities = [];
        } finally {
            this.isLoading = false;
        }
    }

    async loadDetail(opportunityId) {
        this.selectedOppId = opportunityId;
        this.isDetailLoading = true;
        this.errorMessage = '';
        try {
            const res = await getOpportunityDetail({ opportunityId });
            this.selectedDetail = {
                opportunityRecord: res?.opportunityRecord || null,
                interactions: res?.interactions || []
            };
        } catch (err) {
            this.errorMessage = this.safeMessage(err, 'Unable to load opportunity details.');
            this.selectedOppId = null;
        } finally {
            this.isDetailLoading = false;
        }
    }

    get filteredOpportunities() {
        const todayStr = new Date().toISOString().slice(0, 10);
        const term = (this.searchTerm || '').toLowerCase();

        return this.allOpportunities
            .filter((o) => {
                if (this.scope === 'OVERDUE' && (!o.CloseDate || o.CloseDate >= todayStr || o.IsClosed)) return false;
                if (this.scope === 'WON' && !o.IsWon) return false;
                if (this.scope === 'LOST' && !(o.IsClosed && !o.IsWon)) return false;
                if (term) {
                    const nameMatch = (o.Name || '').toLowerCase().includes(term);
                    const acctMatch = (o.Account?.Name || '').toLowerCase().includes(term);
                    if (!nameMatch && !acctMatch) return false;
                }
                return true;
            })
            .sort((a, b) => {
                if (this.sortBy === 'Amount') return (b.Amount || 0) - (a.Amount || 0);
                if (this.sortBy === 'Probability') return (b.Probability || 0) - (a.Probability || 0);
                if (this.sortBy === 'Deal_Health_Score__c') return (b.Deal_Health_Score__c || 0) - (a.Deal_Health_Score__c || 0);
                return (a.CloseDate || '9999-12-31').localeCompare(b.CloseDate || '9999-12-31');
            });
    }

    get kanbanColumns() {
        const stageMap = new Map();
        const seedStages = this.scope === 'OPEN' || this.scope === 'OVERDUE'
            ? OPEN_STAGES
            : this.scope === 'WON'
            ? ['Closed Won']
            : this.scope === 'LOST'
            ? ['Closed Lost']
            : [...OPEN_STAGES, 'Closed Won', 'Closed Lost'];

        seedStages.forEach((s) => stageMap.set(s, { stageName: s, opportunities: [], totalAmount: 0, weightedAmount: 0 }));

        this.filteredOpportunities.forEach((o) => {
            const st = o.StageName || 'Unspecified';
            if (!stageMap.has(st)) {
                stageMap.set(st, { stageName: st, opportunities: [], totalAmount: 0, weightedAmount: 0 });
            }
            const col = stageMap.get(st);
            const amt = Number(o.Amount || 0);
            const prob = Number(o.Probability || 0);
            col.opportunities.push(o);
            col.totalAmount += amt;
            col.weightedAmount += o.IsClosed ? 0 : Math.round((amt * prob) / 100);
        });

        return Array.from(stageMap.values());
    }

    handleFilterChange(event) {
        const prevOpen = this.scope === 'OPEN' || this.scope === 'OVERDUE';
        const prevHealth = this.dealHealth;
        this.searchTerm = event.detail.searchTerm;
        this.scope = event.detail.scope;
        this.dealHealth = event.detail.dealHealth;
        this.sortBy = event.detail.sortBy;

        const nextOpen = this.scope === 'OPEN' || this.scope === 'OVERDUE';
        if (prevOpen !== nextOpen || prevHealth !== this.dealHealth) {
            this.loadOpportunities();
        }
    }

    handleRefresh() {
        this.loadOpportunities();
    }

    handleSelectOpportunity(event) {
        if (event.detail?.opportunityId) {
            this.loadDetail(event.detail.opportunityId);
        }
    }

    handleBackToBoard() {
        this.selectedOppId = null;
        this.loadOpportunities();
    }

    handleNewOpportunity() {
        this.editingOpp = null;
        this.presetStage = '';
        this.showFormModal = true;
    }

    handleEditFromDetail(event) {
        this.editingOpp = event.detail.opportunityRecord;
        this.presetStage = '';
        this.showFormModal = true;
    }

    handleCloseForm() {
        this.showFormModal = false;
        this.editingOpp = null;
        this.presetStage = '';
    }

    async handleStageChange(event) {
        const { opportunityId, targetStage } = event.detail;
        const opp = this.allOpportunities.find((o) => o.Id === opportunityId);
        if (!opp || opp.StageName === targetStage) {
            return;
        }
        // Closed Lost requires Loss_Reason__c -> open form modal instead of direct update
        if (targetStage === 'Closed Lost') {
            this.editingOpp = opp;
            this.presetStage = 'Closed Lost';
            this.showFormModal = true;
            return;
        }

        this.isLoading = true;
        try {
            await updateOpportunity({ updatedOpp: { Id: opportunityId, StageName: targetStage } });
            this.toast('Stage Updated', `Moved to ${targetStage}.`, 'success');
            await this.loadOpportunities();
        } catch (err) {
            this.toast('Update Failed', this.safeMessage(err, 'Unable to update Opportunity stage.'), 'error');
            this.isLoading = false;
        }
    }

    async handleSaveOpportunity(event) {
        const { opportunity, isEdit } = event.detail;
        this.isSaving = true;
        try {
            const saved = isEdit
                ? await updateOpportunity({ updatedOpp: opportunity })
                : await createOpportunity({ newOpp: opportunity });
            this.toast('Success', isEdit ? 'Opportunity updated.' : 'Opportunity created.', 'success');
            this.handleCloseForm();
            if (this.selectedOppId && saved?.Id) {
                await this.loadDetail(saved.Id);
            }
            await this.loadOpportunities();
        } catch (err) {
            const msg = this.safeMessage(err, 'Unable to save Opportunity.');
            this.errorMessage = msg;
            this.toast('Error', msg, 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleRecalculate(event) {
        const opportunityId = event.detail?.opportunityId;
        if (!opportunityId) return;
        this.isBusy = true;
        try {
            await recalculateDealHealth({ opportunityId });
            this.toast('Health Updated', 'Opportunity deal health recalculated.', 'success');
            if (this.selectedOppId === opportunityId) {
                await this.loadDetail(opportunityId);
            }
            await this.loadOpportunities();
        } catch (err) {
            this.toast('Error', this.safeMessage(err, 'Unable to recalculate deal health.'), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    handleDismissError() {
        this.errorMessage = '';
    }

    safeMessage(err, fallback) {
        return err?.body?.message || fallback;
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
