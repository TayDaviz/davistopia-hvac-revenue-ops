import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import scheduleFollowUp from '@salesforce/apex/RevenueOperationsController.scheduleFollowUp';
const money = (v) => new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 }).format(v || 0);
const dayDelta = (date) => {
    const now = new Date();
    const today = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate());
    return Math.round((Date.parse(`${date}T00:00:00Z`) - today) / 86400000);
};
const newRequestKey = () => crypto.randomUUID();
export default class FollowUpCenter extends LightningElement {
    @api recoveryRecords = [];
    @api summary = {};
    filter = 'all';
    selectedId;
    scheduleDate = '';
    requestKey;
    isSaving = false;
    get eligible() {
        return this.recoveryRecords.filter((r) => r.Estimate_Sent_Date__c
            && r.Follow_Up_Status__c !== 'Completed');
    }
    get overdueCount() { return this.summary.overdueCount || 0; }
    get overdueValue() { return money(this.summary.overdueValue); }
    get dueTodayCount() { return this.summary.dueTodayCount || 0; }
    get missingFollowUpCount() { return this.summary.missingFollowUpCount || 0; }
    get visibleCount() {
        if (this.filter === 'overdue') return this.overdueCount;
        if (this.filter === 'today') return this.dueTodayCount;
        if (this.filter === 'scheduled') return this.summary.scheduledCount || 0;
        if (this.filter === 'missing') return this.missingFollowUpCount;
        return this.summary.activeEstimateCount || 0;
    }
    get activeEstimateValue() { return money(this.summary.activeEstimateValue); }
    get hiddenRecoveryCount() {
        return Math.max((this.summary.activeEstimateCount || 0) - this.recoveryRecords.length, 0);
    }
    get filters() {
        const options = [
            ['all', 'All active estimates'], ['overdue', 'Overdue'],
            ['today', 'Due today'], ['scheduled', 'Scheduled'], ['missing', 'Missing date']
        ];
        return options.map(([value, label]) => ({ value, label, className: value === this.filter ? 'filter active' : 'filter' }));
    }
    get filteredRows() {
        let rows = this.eligible.map((r) => {
            const delta = r.Next_Follow_Up_Date__c ? dayDelta(r.Next_Follow_Up_Date__c) : null;
            const overdue = delta !== null && delta < 0;
            const missing = delta === null;
            const statusLabel = overdue ? 'Overdue' : delta === 0 ? 'Due today' : delta > 0 ? 'Scheduled' : 'Missing date';
            return {
                ...r, amountLabel: money(r.Amount), overdue, missing,
                statusLabel, statusClass: `pill ${overdue ? 'red' : missing ? 'gray' : delta === 0 ? 'amber' : 'green'}`,
                rowClass: overdue ? 'overdue-row' : '',
                daysLateLabel: overdue ? `${Math.abs(delta)} days` : '—'
            };
        });
        if (this.filter === 'overdue') rows = rows.filter((r) => r.overdue);
        if (this.filter === 'today') rows = rows.filter((r) => r.Next_Follow_Up_Date__c && dayDelta(r.Next_Follow_Up_Date__c) === 0);
        if (this.filter === 'scheduled') rows = rows.filter((r) => r.Next_Follow_Up_Date__c && dayDelta(r.Next_Follow_Up_Date__c) > 0);
        if (this.filter === 'missing') rows = rows.filter((r) => r.missing);
        return rows.sort((a, b) => (a.Next_Follow_Up_Date__c || '9999').localeCompare(b.Next_Follow_Up_Date__c || '9999'));
    }
    get showSchedule() { return !!this.selectedId; }
    get selectedName() { return this.recoveryRecords.find((r) => r.Id === this.selectedId)?.Name || ''; }
    setFilter(event) { this.filter = event.currentTarget.dataset.value; }
    openRecord(event) { this.dispatchEvent(new CustomEvent('openopportunity', { detail: event.currentTarget.dataset.id, bubbles: true, composed: true })); }
    schedule(event) {
        this.selectedId = event.currentTarget.dataset.id;
        this.scheduleDate = '';
        this.requestKey = newRequestKey();
    }
    closeSchedule() { this.selectedId = undefined; this.requestKey = undefined; }
    changeDate(event) { this.scheduleDate = event.target.value; }
    async saveSchedule() {
        if (!this.scheduleDate || this.isSaving) {
            if (!this.scheduleDate) this.toast('Choose a next follow-up date.', 'error');
            return;
        }
        this.isSaving = true;
        try {
            await scheduleFollowUp({
                opportunityId: this.selectedId,
                nextDate: this.scheduleDate,
                requestKey: this.requestKey
            });
            this.closeSchedule();
            this.notifyRefresh();
            this.toast('Follow-up scheduled and Task assigned to the Opportunity owner.', 'success');
        } catch (e) {
            this.toast(e?.body?.message || 'The follow-up could not be scheduled.', 'error');
        } finally {
            this.isSaving = false;
        }
    }
    notifyRefresh() { this.dispatchEvent(new CustomEvent('refresh', { bubbles: true, composed: true })); }
    toast(message, variant) { this.dispatchEvent(new ShowToastEvent({ title: variant === 'error' ? 'Action not completed' : 'Follow-up updated', message, variant })); }
}
