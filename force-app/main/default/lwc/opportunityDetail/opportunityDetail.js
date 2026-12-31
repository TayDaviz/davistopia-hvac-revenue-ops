import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import scheduleFollowUp from '@salesforce/apex/RevenueOperationsController.scheduleFollowUp';
import recordCustomerContact from '@salesforce/apex/RevenueOperationsController.recordCustomerContact';
import completeFollowUpTask from '@salesforce/apex/RevenueOperationsController.completeFollowUpTask';
import updateOpportunityDetails from '@salesforce/apex/RevenueOperationsController.updateOpportunityDetails';
import getPrimaryContact from '@salesforce/apex/RevenueOperationsController.getPrimaryContact';
import getOpportunityTasks from '@salesforce/apex/RevenueOperationsController.getOpportunityTasks';

const STAGES = ['New Lead', 'Contacted', 'Appointment Scheduled', 'Estimate Sent', 'Follow-Up', 'Closed Won', 'Closed Lost'];
const LOST = ['Price', 'Competitor', 'Financing', 'No Response', 'Customer Deferred', 'Other'];
const CONTACT_OUTCOMES = ['Connected', 'Left voicemail', 'No answer', 'Customer requested callback', 'Other'];
const requestKey = () => crypto.randomUUID();
const localDate = () => {
    const date = new Date();
    date.setMinutes(date.getMinutes() - date.getTimezoneOffset());
    return date.toISOString().slice(0, 10);
};
const money = (v) => new Intl.NumberFormat('en-US', {
    style: 'currency',
    currency: 'USD',
    maximumFractionDigits: 0
}).format(v || 0);

export default class OpportunityDetail extends LightningElement {
    @api records = [];
    @api recordId;
    @api selectedOpportunity;
    _refreshVersion;
    stage;
    lostReason;
    objection;
    nextDate;
    contactDate = localDate();
    contactOutcome = CONTACT_OUTCOMES[0];
    contactNotes = '';
    contactRequestKey = requestKey();
    scheduleRequestKey = requestKey();
    activityTasks = [];
    contact;
    contactError;
    tasksError;
    loadingTasks = true;
    isSavingContact = false;
    isScheduling = false;
    completingTaskId;

    get record() {
        const result = this.selectedOpportunity || this.records.find((r) => r.Id === this.recordId);
        if (result && this.stage === undefined) {
            this.stage = result.StageName;
            this.lostReason = result.Lost_Reason__c || '';
            this.objection = result.Customer_Objection__c || '';
            this.nextDate = result.Next_Follow_Up_Date__c;
        }
        return result;
    }

    @api
    get refreshVersion() { return this._refreshVersion; }
    set refreshVersion(value) {
        const changed = value !== this._refreshVersion;
        this._refreshVersion = value;
        this.stage = undefined;
        this.lostReason = undefined;
        this.objection = undefined;
        this.nextDate = undefined;
        if (changed && this.isConnected) {
            this.loadContact();
            this.loadTasks();
        }
    }

    get amount() { return money(this.record?.Amount); }
    get address() {
        const account = this.record?.Account;
        return [account?.BillingStreet, account?.BillingCity, account?.BillingState, account?.BillingPostalCode]
            .filter(Boolean).join(', ') || 'Not provided';
    }
    get contactName() {
        if (this.contactError) return 'Contact lookup unavailable';
        return this.contact?.Name || 'No account contact recorded';
    }
    get contactEmail() {
        if (this.contactError) return 'Unavailable';
        return this.contact?.Email || 'Not provided';
    }
    get contactPhone() { return this.contact?.Phone || this.record?.Account?.Phone || 'Not provided'; }
    get stageOptions() { return STAGES.map((value) => ({ label: value, value })); }
    get lostOptions() { return [{ label: 'Select a reason', value: '' }, ...LOST.map((value) => ({ label: value, value }))]; }
    get contactOutcomeOptions() { return CONTACT_OUTCOMES.map((value) => ({ label: value, value })); }
    get taskRows() {
        return this.activityTasks.map((task) => ({
            ...task,
            taskDate: task.ActivityDate || 'No due date',
            actionType: task.Revenue_Operations_Action__c || 'Other Task',
            ownerName: task.Owner?.Name || 'Unknown owner',
            contactName: task.Who?.Name || '',
            isOpen: task.Status !== 'Completed',
            disabled: !!this.completingTaskId,
            completeLabel: task.Status === 'Completed' ? 'Completed' : 'Complete Task'
        }));
    }

    connectedCallback() {
        this.loadContact();
        this.loadTasks();
    }

    changeStage(event) { this.stage = event.detail.value; }
    changeLostReason(event) { this.lostReason = event.detail.value; }
    changeObjection(event) { this.objection = event.detail.value; }
    changeDate(event) { this.nextDate = event.target.value; }
    changeContactDate(event) { this.contactDate = event.target.value; }
    changeContactOutcome(event) { this.contactOutcome = event.detail.value; }
    changeContactNotes(event) { this.contactNotes = event.target.value; }
    goBack() { this.dispatchEvent(new CustomEvent('back', { bubbles: true, composed: true })); }

    async save() {
        try {
            await updateOpportunityDetails({
                opportunityId: this.recordId,
                stageName: this.stage,
                objection: this.objection,
                lostReason: this.lostReason
            });
            this.notify();
            this.toast('Opportunity details saved.', 'success');
        } catch (error) {
            this.toast(error?.body?.message || 'Opportunity could not be saved.', 'error');
        }
    }

    async loadContact() {
        if (!this.recordId) return;
        this.contactError = undefined;
        try {
            this.contact = await getPrimaryContact({ opportunityId: this.recordId });
        } catch (error) {
            this.contactError = error?.body?.message || 'Primary contact details could not be loaded.';
            this.toast(this.contactError, 'error');
        }
    }

    async loadTasks() {
        if (!this.recordId) return;
        this.loadingTasks = true;
        this.tasksError = undefined;
        try {
            this.activityTasks = await getOpportunityTasks({ opportunityId: this.recordId });
        } catch (error) {
            this.tasksError = error?.body?.message || 'Related Tasks could not be loaded.';
            this.toast(this.tasksError, 'error');
        } finally {
            this.loadingTasks = false;
        }
    }

    async recordContact() {
        if (!this.contactDate || !this.contactOutcome || this.isSavingContact) return;
        this.isSavingContact = true;
        try {
            await recordCustomerContact({
                opportunityId: this.recordId,
                contactDate: this.contactDate,
                outcome: this.contactOutcome,
                notes: this.contactNotes,
                requestKey: this.contactRequestKey
            });
            this.contactRequestKey = requestKey();
            this.contactNotes = '';
            this.notify();
            this.toast('Customer contact saved to the Opportunity timeline.', 'success');
        } catch (error) {
            this.toast(error?.body?.message || 'Customer contact could not be recorded.', 'error');
        } finally {
            this.isSavingContact = false;
        }
    }

    async saveFollowUp() {
        if (!this.nextDate || this.isScheduling) {
            if (!this.nextDate) this.toast('Choose a next follow-up date.', 'error');
            return;
        }
        this.isScheduling = true;
        try {
            await scheduleFollowUp({
                opportunityId: this.recordId,
                nextDate: this.nextDate,
                requestKey: this.scheduleRequestKey
            });
            this.scheduleRequestKey = requestKey();
            this.notify();
            this.toast('Follow-up scheduled and Task assigned to the Opportunity owner.', 'success');
        } catch (error) {
            this.toast(error?.body?.message || 'Follow-up could not be scheduled.', 'error');
        } finally {
            this.isScheduling = false;
        }
    }

    async completeTask(event) {
        const taskId = event.currentTarget.dataset.id;
        if (!taskId || this.completingTaskId) return;
        this.completingTaskId = taskId;
        try {
            await completeFollowUpTask({ taskId });
            this.notify();
            this.toast('Task completed. Customer contact was not changed.', 'success');
        } catch (error) {
            this.toast(error?.body?.message || 'Task could not be completed.', 'error');
        } finally {
            this.completingTaskId = undefined;
        }
    }

    notify() { this.dispatchEvent(new CustomEvent('refresh', { bubbles: true, composed: true })); }
    toast(message, variant) {
        this.dispatchEvent(new ShowToastEvent({
            title: variant === 'error' ? 'Action not completed' : 'Opportunity updated',
            message,
            variant
        }));
    }
}
