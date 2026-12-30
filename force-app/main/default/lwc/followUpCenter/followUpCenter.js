import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import updateFollowUp from '@salesforce/apex/RevenueOperationsController.updateFollowUp';
import createFollowUpTask from '@salesforce/apex/RevenueOperationsController.createFollowUpTask';
const OPEN = ['New Lead', 'Contacted', 'Appointment Scheduled', 'Estimate Sent', 'Follow-Up'];
const money = (v) => new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 }).format(v || 0);
const dayDelta = (date) => Math.floor((new Date(`${date}T00:00:00`) - new Date(new Date().toDateString())) / 86400000);
export default class FollowUpCenter extends LightningElement {
    @api records = [];
    filter = 'all';
    selectedId;
    scheduleDate = '';
    showTask = false;
    taskSubject = 'Follow up on HVAC estimate';
    taskDate;
    taskComments = '';
    error;
    get eligible() { return this.records.filter((r) => OPEN.includes(r.StageName) && r.Estimate_Sent_Date__c); }
    get overdueCount() { return this.eligible.filter((r) => r.Next_Follow_Up_Date__c && dayDelta(r.Next_Follow_Up_Date__c) < 0).length; }
    get dueTodayCount() { return this.eligible.filter((r) => r.Next_Follow_Up_Date__c && dayDelta(r.Next_Follow_Up_Date__c) === 0).length; }
    get visibleCount() { return this.filteredRows.length; }
    get filters() {
        const options = [['all', 'All open estimates'], ['overdue', 'Overdue'], ['today', 'Due today'], ['scheduled', 'Scheduled'], ['completed', 'Completed']];
        return options.map(([value, label]) => ({ value, label, className: value === this.filter ? 'filter active' : 'filter' }));
    }
    get filteredRows() {
        let rows = this.eligible.map((r) => {
            const delta = r.Next_Follow_Up_Date__c ? dayDelta(r.Next_Follow_Up_Date__c) : null;
            const overdue = delta !== null && delta < 0;
            const done = r.Follow_Up_Status__c === 'Completed';
            const statusLabel = done ? 'Completed' : overdue ? 'Overdue' : delta === 0 ? 'Due today' : delta > 0 ? 'Scheduled' : r.Follow_Up_Status__c || 'Not scheduled';
            return {
                ...r, amountLabel: money(r.Amount), overdue, done,
                statusLabel, statusClass: `pill ${overdue ? 'red' : done ? 'gray' : delta === 0 ? 'amber' : 'green'}`,
                rowClass: overdue ? 'overdue-row' : '',
                daysLateLabel: overdue ? `${Math.abs(delta)} days` : '—'
            };
        });
        if (this.filter === 'overdue') rows = rows.filter((r) => r.overdue);
        if (this.filter === 'today') rows = rows.filter((r) => r.Next_Follow_Up_Date__c && dayDelta(r.Next_Follow_Up_Date__c) === 0);
        if (this.filter === 'scheduled') rows = rows.filter((r) => r.Next_Follow_Up_Date__c && dayDelta(r.Next_Follow_Up_Date__c) > 0 && !r.done);
        if (this.filter === 'completed') rows = rows.filter((r) => r.done);
        return rows.sort((a, b) => (a.Next_Follow_Up_Date__c || '9999').localeCompare(b.Next_Follow_Up_Date__c || '9999'));
    }
    get showSchedule() { return !!this.selectedId && !this.showTask; }
    get selectedName() { return this.records.find((r) => r.Id === this.selectedId)?.Name || ''; }
    setFilter(event) { this.filter = event.currentTarget.dataset.value; }
    openRecord(event) { this.dispatchEvent(new CustomEvent('openopportunity', { detail: event.currentTarget.dataset.id, bubbles: true, composed: true })); }
    async complete(event) {
        try { await updateFollowUp({ opportunityId: event.currentTarget.dataset.id, nextDate: null, completed: true }); this.notifyRefresh(); }
        catch (e) { this.toast(e?.body?.message || 'Follow-up could not be completed.', 'error'); }
    }
    schedule(event) { this.selectedId = event.currentTarget.dataset.id; this.scheduleDate = ''; }
    closeSchedule() { this.selectedId = undefined; }
    openTask(event) { this.selectedId = event.currentTarget.dataset.id; this.taskDate = this.records.find((r) => r.Id === this.selectedId)?.Next_Follow_Up_Date__c || new Date().toISOString().slice(0, 10); this.showTask = true; }
    closeTask() { this.showTask = false; this.selectedId = undefined; }
    changeDate(event) { this.scheduleDate = event.target.value; }
    changeSubject(event) { this.taskSubject = event.target.value; }
    changeTaskDate(event) { this.taskDate = event.target.value; }
    changeTaskComments(event) { this.taskComments = event.target.value; }
    async saveSchedule() {
        if (!this.scheduleDate) { this.toast('Choose a next follow-up date.', 'error'); return; }
        try { await updateFollowUp({ opportunityId: this.selectedId, nextDate: this.scheduleDate, completed: false }); this.closeSchedule(); this.notifyRefresh(); }
        catch (e) { this.toast(e?.body?.message || 'The follow-up could not be scheduled.', 'error'); }
    }
    async createTask() {
        try {
            await createFollowUpTask({ opportunityId: this.selectedId, subject: this.taskSubject, dueDate: this.taskDate, comments: this.taskComments });
            this.closeTask();
            this.toast('Follow-up task created and assigned to the opportunity owner.', 'success');
        } catch (e) {
            this.toast(e?.body?.message || 'Follow-up task could not be created.', 'error');
        }
    }
    notifyRefresh() { this.dispatchEvent(new CustomEvent('refresh', { bubbles: true, composed: true })); }
    toast(message, variant) { this.dispatchEvent(new ShowToastEvent({ title: variant === 'error' ? 'Action not completed' : 'Follow-up updated', message, variant })); }
}
