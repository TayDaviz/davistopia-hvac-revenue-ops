import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import updateFollowUp from '@salesforce/apex/RevenueOperationsController.updateFollowUp';
import updateOpportunityDetails from '@salesforce/apex/RevenueOperationsController.updateOpportunityDetails';
import createFollowUpTask from '@salesforce/apex/RevenueOperationsController.createFollowUpTask';
import getPrimaryContact from '@salesforce/apex/RevenueOperationsController.getPrimaryContact';
const STAGES = ['New Lead', 'Contacted', 'Appointment Scheduled', 'Estimate Sent', 'Follow-Up', 'Closed Won', 'Closed Lost'];
const LOST = ['Price', 'Competitor', 'Financing', 'No Response', 'Customer Deferred', 'Other'];
const money = (v) => new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 }).format(v || 0);
export default class OpportunityDetail extends LightningElement {
    @api records = [];
    @api recordId;
    _refreshVersion;
    stage;
    lostReason;
    objection;
    nextDate;
    showTask = false;
    taskSubject = 'Follow up on HVAC estimate';
    taskDate;
    taskComments = '';
    contact;
    get record() {
        const result = this.records.find((r) => r.Id === this.recordId);
        if (result && this.stage === undefined) {
            this.stage = result.StageName; this.lostReason = result.Lost_Reason__c || ''; this.objection = result.Customer_Objection__c || ''; this.nextDate = result.Next_Follow_Up_Date__c;
        }
        return result;
    }
    @api
    get refreshVersion() { return this._refreshVersion; }
    set refreshVersion(value) {
        this._refreshVersion = value;
        this.stage = undefined;
        this.lostReason = undefined;
        this.objection = undefined;
        this.nextDate = undefined;
    }
    get amount() { return money(this.record?.Amount); }
    get address() { const a = this.record?.Account; return [a?.BillingStreet, a?.BillingCity, a?.BillingState, a?.BillingPostalCode].filter(Boolean).join(', ') || 'Not provided'; }
    get contactName() { return this.contact?.Name || 'No primary contact recorded'; }
    get contactEmail() { return this.contact?.Email || 'Not provided'; }
    get contactPhone() { return this.contact?.Phone || this.record?.Account?.Phone || 'Not provided'; }
    connectedCallback() { this.loadContact(); }
    get stageOptions() { return STAGES.map((value) => ({ label: value, value })); }
    get lostOptions() { return [{ label: 'Select a reason', value: '' }, ...LOST.map((value) => ({ label: value, value }))]; }
    changeStage(e) { this.stage = e.detail.value; }
    changeLostReason(e) { this.lostReason = e.detail.value; }
    changeObjection(e) { this.objection = e.detail.value; }
    changeDate(e) { this.nextDate = e.target.value; }
    goBack() { this.dispatchEvent(new CustomEvent('back', { bubbles: true, composed: true })); }
    async save() {
        try { await updateOpportunityDetails({ opportunityId: this.recordId, stageName: this.stage, objection: this.objection, lostReason: this.lostReason }); this.notify(); }
        catch (e) { this.toast(e?.body?.message || 'Opportunity could not be saved.', 'error'); }
    }
    async loadContact() {
        if (!this.recordId) return;
        try {
            this.contact = await getPrimaryContact({ opportunityId: this.recordId });
        } catch (e) {
            this.toast(e?.body?.message || 'Primary contact details could not be loaded.', 'error');
        }
    }
    async saveFollowUp() {
        try { await updateFollowUp({ opportunityId: this.recordId, nextDate: this.nextDate || null, completed: false }); this.notify(); }
        catch (e) { this.toast(e?.body?.message || 'Follow-up could not be saved.', 'error'); }
    }
    openTask() { this.taskDate = this.nextDate || new Date().toISOString().slice(0, 10); this.showTask = true; }
    closeTask() { this.showTask = false; }
    changeSubject(e) { this.taskSubject = e.target.value; }
    changeTaskDate(e) { this.taskDate = e.target.value; }
    changeTaskComments(e) { this.taskComments = e.target.value; }
    async createTask() {
        try { await createFollowUpTask({ opportunityId: this.recordId, subject: this.taskSubject, dueDate: this.taskDate, comments: this.taskComments }); this.closeTask(); this.toast('Follow-up task created.', 'success'); this.notify(); }
        catch (e) { this.toast(e?.body?.message || 'Task could not be created.', 'error'); }
    }
    notify() { this.dispatchEvent(new CustomEvent('refresh', { bubbles: true, composed: true })); }
    toast(message, variant) { this.dispatchEvent(new ShowToastEvent({ title: variant === 'error' ? 'Action not completed' : 'Opportunity updated', message, variant })); }
}
