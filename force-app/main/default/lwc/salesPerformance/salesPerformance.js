import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getSalespersonQueue from '@salesforce/apex/RevenueOperationsController.getSalespersonQueue';

const money = (v) => new Intl.NumberFormat('en-US', {
    style: 'currency',
    currency: 'USD',
    maximumFractionDigits: 0
}).format(v || 0);
const dayDelta = (date) => {
    const now = new Date();
    const today = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate());
    return Math.round((Date.parse(`${date}T00:00:00Z`) - today) / 86400000);
};

export default class SalesPerformance extends LightningElement {
    @api records = [];
    @api summary = {};
    selectedRep = 'all';
    queueRecords = [];
    loadingQueue = false;
    queueError;
    _refreshVersion;
    queueRequestId = 0;

    connectedCallback() {
        this.loadWorkspaceQueue();
    }

    @api
    get refreshVersion() { return this._refreshVersion; }
    set refreshVersion(value) {
        const changed = value !== this._refreshVersion;
        this._refreshVersion = value;
        if (changed && this.isConnected) this.loadWorkspaceQueue();
    }

    get repStats() {
        if (this.selectedRep === 'all') {
            return {
                outstanding: this.summary.activeEstimateCount || 0,
                outstandingValue: this.summary.activeEstimateValue || 0,
                overdue: this.summary.overdueCount || 0
            };
        }
        return (this.summary.salespeople || []).find((row) => row.filterValue === this.selectedRep)
            || { outstanding: 0, outstandingValue: 0, overdue: 0 };
    }

    get repOptions() {
        return [
            { label: 'All salespeople', value: 'all' },
            ...[...(this.summary.salespeople || [])]
                .sort((a, b) => a.name.localeCompare(b.name))
                .map((row) => ({ label: row.name, value: row.filterValue }))
        ];
    }

    get workspaceTitle() {
        const selected = (this.summary.salespeople || []).find((row) => row.filterValue === this.selectedRep);
        return this.selectedRep === 'all' ? 'Team action queue' : `${selected?.name || this.selectedRep} action queue`;
    }

    get workspaceRows() {
        return this.queueRecords.map((record) => {
            const delta = record.Next_Follow_Up_Date__c
                ? dayDelta(record.Next_Follow_Up_Date__c) : null;
            const overdue = delta !== null && delta < 0;
            return {
                ...record,
                amount: money(record.Amount),
                nextFollowUp: record.Next_Follow_Up_Date__c || 'No date scheduled',
                followUp: overdue ? `${Math.abs(delta)} days overdue`
                    : delta === 0 ? 'Due today'
                        : delta > 0 ? `Due ${record.Next_Follow_Up_Date__c}` : 'No date scheduled',
                statusClass: overdue ? 'action-status overdue' : 'action-status'
            };
        });
    }

    get workspaceCount() { return this.repStats.outstanding; }
    get workspaceOverdueCount() { return this.repStats.overdue; }
    get workspaceQuotedValue() { return money(this.repStats.outstandingValue); }
    get showEmptyQueue() { return !this.loadingQueue && !this.queueError && !this.workspaceRows.length; }
    get queueDescription() {
        return `Top ${this.workspaceRows.length} of ${this.workspaceCount} active estimates, ordered by follow-up date.`;
    }

    get rawRows() {
        return [...(this.summary.salespeople || [])].sort((a, b) => a.name.localeCompare(b.name));
    }
    get teamQuoted() { return money(this.summary.quotedValue); }
    get rows() {
        const max = Math.max(...this.rawRows.map((row) => row.quoteValue || 0), 1);
        return this.rawRows.map((row) => ({
            ...row,
            initials: row.name.split(' ').map((part) => part[0]).join('').slice(0, 2),
            quoted: money(row.quoteValue),
            wonValue: money(row.wonValue),
            barStyle: `width:${Math.max(((row.quoteValue || 0) / max) * 100, row.quoteValue ? 4 : 0)}%`
        }));
    }

    async loadWorkspaceQueue() {
        const requestId = ++this.queueRequestId;
        this.loadingQueue = true;
        this.queueError = undefined;
        this.queueRecords = [];
        try {
            const records = await getSalespersonQueue({
                salespersonFilter: this.selectedRep
            });
            if (requestId === this.queueRequestId) this.queueRecords = records;
        } catch (error) {
            if (requestId === this.queueRequestId) {
                this.queueError = error?.body?.message || 'The salesperson action queue could not be loaded.';
                this.toast(this.queueError, 'error');
            }
        } finally {
            if (requestId === this.queueRequestId) this.loadingQueue = false;
        }
    }

    changeRep(event) {
        this.selectedRep = event.detail.value;
        this.loadWorkspaceQueue();
    }

    openRecord(event) {
        this.dispatchEvent(new CustomEvent('openopportunity', {
            detail: event.currentTarget.dataset.id,
            bubbles: true,
            composed: true
        }));
    }

    toast(message, variant) {
        this.dispatchEvent(new ShowToastEvent({
            title: variant === 'error' ? 'Queue unavailable' : 'Queue updated',
            message,
            variant
        }));
    }
}
