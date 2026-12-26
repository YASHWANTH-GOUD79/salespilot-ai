import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import LightningConfirm from 'lightning/confirm';
import getFollowUpTasks from '@salesforce/apex/FollowUpController.getFollowUpTasks';
import getFollowUpDetail from '@salesforce/apex/FollowUpController.getFollowUpDetail';
import createFollowUpForLead from '@salesforce/apex/FollowUpController.createFollowUpForLead';
import completeFollowUpTask from '@salesforce/apex/FollowUpController.completeFollowUpTask';
import rescheduleFollowUpTask from '@salesforce/apex/FollowUpController.rescheduleFollowUpTask';
import getLeadOptionsForFollowUp from '@salesforce/apex/FollowUpController.getLeadOptionsForFollowUp';

export default class SalesPilotFollowUpWorkspace extends LightningElement {
    items = [];
    summary = {};
    statusFilter = 'ALL';
    priorityFilter = 'ALL';
    searchTerm = '';
    dueWindow = 'ALL';
    isLoading = false;

    selectedTaskId = null;
    selectedItem = null;
    isDetailLoading = false;
    isBusy = false;

    showModal = false;
    modalMode = 'CREATE';
    modalTargetItem = null;
    leadOptions = [];
    isSaving = false;

    errorMessage = '';

    connectedCallback() {
        this.loadTasks();
    }

    get isDetailView() {
        return !!this.selectedTaskId;
    }

    get filteredItems() {
        if (this.dueWindow === 'ALL') {
            return this.items;
        }
        const today = new Date();
        const todayStr = today.toISOString().slice(0, 10);
        const weekEnd = new Date(today);
        weekEnd.setDate(today.getDate() + 7);
        const weekEndStr = weekEnd.toISOString().slice(0, 10);

        return (this.items || []).filter((it) => {
            const rawDate = it.followUpDueAt ? it.followUpDueAt.slice(0, 10) : it.activityDate;
            if (!rawDate) return false;
            if (this.dueWindow === 'TODAY') return rawDate === todayStr;
            if (this.dueWindow === 'WEEK') return rawDate >= todayStr && rawDate <= weekEndStr;
            return true;
        });
    }

    async loadTasks() {
        this.isLoading = true;
        this.errorMessage = '';
        try {
            const res = await getFollowUpTasks({
                statusFilter: this.statusFilter,
                priorityFilter: this.priorityFilter,
                searchTerm: this.searchTerm || null
            });
            this.items = res?.items || [];
            this.summary = res?.summary || {};
        } catch (err) {
            this.errorMessage = this.safeMessage(err, 'Unable to load follow-up tasks.');
            this.items = [];
        } finally {
            this.isLoading = false;
        }
    }

    async loadDetail(taskId) {
        this.selectedTaskId = taskId;
        this.isDetailLoading = true;
        this.errorMessage = '';
        try {
            this.selectedItem = await getFollowUpDetail({ taskId });
        } catch (err) {
            this.errorMessage = this.safeMessage(err, 'Unable to load task details.');
            this.selectedTaskId = null;
        } finally {
            this.isDetailLoading = false;
        }
    }

    handleFilterChange(event) {
        const prevDue = this.dueWindow;
        const needsServer =
            event.detail.statusFilter !== this.statusFilter ||
            event.detail.priorityFilter !== this.priorityFilter ||
            event.detail.searchTerm !== this.searchTerm;

        this.statusFilter = event.detail.statusFilter;
        this.priorityFilter = event.detail.priorityFilter;
        this.searchTerm = event.detail.searchTerm;
        this.dueWindow = event.detail.dueWindow;

        if (needsServer || prevDue === this.dueWindow) {
            this.loadTasks();
        }
    }

    handleRefresh() {
        this.loadTasks();
    }

    handleViewTask(event) {
        this.loadDetail(event.detail.taskId);
    }

    handleBackToList() {
        this.selectedTaskId = null;
        this.selectedItem = null;
        this.loadTasks();
    }

    async handleOpenCreate() {
        this.modalMode = 'CREATE';
        this.modalTargetItem = null;
        this.showModal = true;
        try {
            this.leadOptions = await getLeadOptionsForFollowUp();
        } catch (err) {
            this.toast('Error', this.safeMessage(err, 'Unable to load open Leads.'), 'error');
        }
    }

    handleOpenReschedule(event) {
        this.modalMode = 'RESCHEDULE';
        this.modalTargetItem = event.detail.item;
        this.showModal = true;
    }

    handleCloseModal() {
        this.showModal = false;
        this.modalTargetItem = null;
    }

    async handleSubmitCreate(event) {
        this.isSaving = true;
        try {
            const res = await createFollowUpForLead({ leadId: event.detail.leadId });
            if (res?.created) {
                this.toast('Follow-Up Created', `Created using ${res.policyUsed}.`, 'success');
            } else {
                this.toast('Skipped', res?.message || 'Follow-up task was not created.', 'warning');
            }
            this.handleCloseModal();
            await this.loadTasks();
        } catch (err) {
            this.toast('Error', this.safeMessage(err, 'Unable to create follow-up task.'), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleSubmitReschedule(event) {
        const { taskId, newDueAt } = event.detail;
        this.isSaving = true;
        try {
            await rescheduleFollowUpTask({ taskId, newDueAt });
            this.toast('Rescheduled', 'Due time updated, escalation recalculated, and reminder reset.', 'success');
            this.handleCloseModal();
            if (this.selectedTaskId === taskId) {
                await this.loadDetail(taskId);
            }
            await this.loadTasks();
        } catch (err) {
            this.toast('Error', this.safeMessage(err, 'Unable to reschedule follow-up task.'), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleCompleteTask(event) {
        const { taskId, subject } = event.detail;
        const confirmed = await LightningConfirm.open({
            message: `Mark "${subject || 'this follow-up'}" as Completed?`,
            variant: 'headerless',
            label: 'Confirm Completion'
        });
        if (!confirmed) return;

        this.isBusy = true;
        try {
            await completeFollowUpTask({ taskId });
            this.toast('Completed', 'Follow-up task marked completed.', 'success');
            if (this.selectedTaskId === taskId) {
                await this.loadDetail(taskId);
            }
            await this.loadTasks();
        } catch (err) {
            this.toast('Error', this.safeMessage(err, 'Unable to complete follow-up task.'), 'error');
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
