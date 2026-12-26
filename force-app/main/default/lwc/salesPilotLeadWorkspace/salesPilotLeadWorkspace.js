import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getLeads from '@salesforce/apex/LeadController.getLeads';
import getLeadDetail from '@salesforce/apex/LeadController.getLeadDetail';
import createLead from '@salesforce/apex/LeadController.createLead';
import updateLead from '@salesforce/apex/LeadController.updateLead';
import recalculateLeadScore from '@salesforce/apex/LeadController.recalculateLeadScore';
import checkLeadDuplicates from '@salesforce/apex/LeadController.checkLeadDuplicates';
import updateInsightApproval from '@salesforce/apex/LeadController.updateInsightApproval';

export default class SalesPilotLeadWorkspace extends LightningElement {
    // List state
    records = [];
    totalCount = 0;
    pageNumber = 1;
    pageSize = 25;
    searchTerm = '';
    status = '';
    classification = '';
    duplicatesOnly = false;
    isListLoading = false;

    // Detail state
    selectedLeadId = null;
    selectedDetail = { leadRecord: null, interactions: [], insights: [] };
    duplicateMatches = [];
    isDetailLoading = false;
    isBusy = false;

    // Modal state
    showFormModal = false;
    editingLead = null;
    isSaving = false;

    errorMessage = '';

    connectedCallback() {
        this.loadLeads();
    }

    get isDetailView() {
        return !!this.selectedLeadId;
    }

    async loadLeads() {
        this.isListLoading = true;
        this.errorMessage = '';
        try {
            const res = await getLeads({
                searchTerm: this.searchTerm || null,
                status: this.status || null,
                classification: this.classification || null,
                duplicatesOnly: this.duplicatesOnly,
                pageSize: this.pageSize,
                pageNumber: this.pageNumber
            });
            this.records = res?.records || [];
            this.totalCount = res?.totalCount || 0;
        } catch (err) {
            this.errorMessage = this.safeMessage(err, 'Unable to load leads.');
            this.records = [];
            this.totalCount = 0;
        } finally {
            this.isListLoading = false;
        }
    }

    async loadLeadDetail(leadId) {
        this.selectedLeadId = leadId;
        this.isDetailLoading = true;
        this.duplicateMatches = [];
        this.errorMessage = '';
        try {
            const res = await getLeadDetail({ leadId });
            this.selectedDetail = {
                leadRecord: res?.leadRecord || null,
                interactions: res?.interactions || [],
                insights: res?.insights || []
            };
        } catch (err) {
            this.errorMessage = this.safeMessage(err, 'Unable to load lead details.');
            this.selectedLeadId = null;
        } finally {
            this.isDetailLoading = false;
        }
    }

    handleFilterChange(event) {
        this.searchTerm = event.detail.searchTerm;
        this.classification = event.detail.classification;
        this.status = event.detail.status;
        this.duplicatesOnly = event.detail.duplicatesOnly;
        this.pageNumber = 1;
        this.loadLeads();
    }

    handleRefreshList() {
        this.loadLeads();
    }

    handlePageChange(event) {
        this.pageNumber = event.detail.pageNumber;
        this.loadLeads();
    }

    handleNewLead() {
        this.editingLead = null;
        this.showFormModal = true;
    }

    handleEditFromDetail(event) {
        this.editingLead = event.detail.leadRecord;
        this.showFormModal = true;
    }

    handleCloseForm() {
        this.showFormModal = false;
        this.editingLead = null;
    }

    handleBackToList() {
        this.selectedLeadId = null;
        this.duplicateMatches = [];
        this.loadLeads();
    }

    handleOpenLeadById(event) {
        if (event.detail?.leadId) {
            this.loadLeadDetail(event.detail.leadId);
        }
    }

    async handleLeadAction(event) {
        const { action, leadId, record } = event.detail;
        if (action === 'view') {
            this.loadLeadDetail(leadId);
        } else if (action === 'edit') {
            this.editingLead = record;
            this.showFormModal = true;
        } else if (action === 'rescore') {
            await this.runRecalculate(leadId);
        } else if (action === 'duplicates') {
            await this.loadLeadDetail(leadId);
            await this.runDuplicateCheck(leadId);
        }
    }

    async handleSaveLead(event) {
        const { lead, isEdit } = event.detail;
        this.isSaving = true;
        this.errorMessage = '';
        try {
            const saved = isEdit
                ? await updateLead({ updatedLead: lead })
                : await createLead({ newLead: lead });
            this.toast('Success', isEdit ? 'Lead updated and re-scored.' : 'Lead created and scored.', 'success');
            this.showFormModal = false;
            this.editingLead = null;

            if (this.selectedLeadId && saved?.Id) {
                await this.loadLeadDetail(saved.Id);
            }
            await this.loadLeads();
        } catch (err) {
            this.errorMessage = this.safeMessage(err, 'Unable to save Lead.');
            this.toast('Error', this.errorMessage, 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleRecalculate(event) {
        await this.runRecalculate(event.detail?.leadId);
    }

    async runRecalculate(leadId) {
        if (!leadId) return;
        this.isBusy = true;
        try {
            await recalculateLeadScore({ leadId });
            this.toast('Score Updated', 'Lead intelligence score recalculated.', 'success');
            if (this.selectedLeadId === leadId) {
                await this.loadLeadDetail(leadId);
            }
            await this.loadLeads();
        } catch (err) {
            this.toast('Error', this.safeMessage(err, 'Unable to recalculate lead score.'), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleCheckDuplicates(event) {
        await this.runDuplicateCheck(event.detail?.leadId);
    }

    async runDuplicateCheck(leadId) {
        if (!leadId) return;
        this.isBusy = true;
        try {
            const matches = await checkLeadDuplicates({ leadIds: [leadId] });
            this.duplicateMatches = matches || [];
            if (this.duplicateMatches.length > 0) {
                this.toast('Duplicates Found', `${this.duplicateMatches.length} potential duplicate match(es) detected.`, 'warning');
            } else {
                this.toast('No Duplicates', 'No potential duplicate leads were found.', 'success');
            }
        } catch (err) {
            this.toast('Error', this.safeMessage(err, 'Unable to run duplicate detection.'), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    async handleInsightApproval(event) {
        const { insightId, approvalStatus } = event.detail;
        this.isBusy = true;
        try {
            await updateInsightApproval({ insightId, approvalStatus });
            this.toast('Updated', `Insight marked ${approvalStatus}.`, 'success');
            if (this.selectedLeadId) {
                await this.loadLeadDetail(this.selectedLeadId);
            }
        } catch (err) {
            this.toast('Error', this.safeMessage(err, 'Unable to update insight approval.'), 'error');
        } finally {
            this.isBusy = false;
        }
    }

    handleDismissError() {
        this.errorMessage = '';
    }

    safeMessage(err, fallback) {
        if (err?.body?.message) {
            return err.body.message;
        }
        return fallback;
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}
