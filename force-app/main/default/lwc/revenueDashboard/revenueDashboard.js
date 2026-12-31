import { LightningElement, api } from 'lwc';

const money = (value) => new Intl.NumberFormat('en-US', {
    style: 'currency',
    currency: 'USD',
    maximumFractionDigits: 0
}).format(value || 0);
const STAGE_ORDER = ['New Lead', 'Contacted', 'Appointment Scheduled', 'Estimate Sent', 'Follow-Up'];
const dayDelta = (date) => {
    const now = new Date();
    const today = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate());
    return Math.round((Date.parse(`${date}T00:00:00Z`) - today) / 86400000);
};

export default class RevenueDashboard extends LightningElement {
    @api records = [];
    @api summary = {};

    get openCount() { return this.summary.openCount || 0; }
    get quotedValue() { return money(this.summary.quotedValue); }
    get awaitingCount() { return this.summary.awaitingCount || 0; }
    get overdueCount() { return this.summary.overdueCount || 0; }
    get overdueValue() { return money(this.summary.overdueValue); }
    get wonCount() { return this.summary.wonCount || 0; }
    get lostCount() { return this.summary.lostCount || 0; }
    get wonValue() { return money(this.summary.wonValue); }
    get conversionRate() { return this.summary.conversionRate || 0; }
    get missingFollowUpCount() { return this.summary.missingFollowUpCount || 0; }
    get dueTodayCount() { return this.summary.dueTodayCount || 0; }
    get scheduledCount() { return this.summary.scheduledCount || 0; }
    get isEmpty() { return !this.summary.totalRecordCount; }
    get stageRows() {
        const rows = (this.summary.stageRows || [])
            .filter((row) => !row.closed)
            .sort((a, b) => {
                const aIndex = STAGE_ORDER.indexOf(a.name);
                const bIndex = STAGE_ORDER.indexOf(b.name);
                return (aIndex < 0 ? STAGE_ORDER.length : aIndex)
                    - (bIndex < 0 ? STAGE_ORDER.length : bIndex)
                    || a.name.localeCompare(b.name);
            });
        const max = Math.max(...rows.map((row) => row.amount || 0), 1);
        return rows.map((row) => ({
            ...row,
            amount: money(row.amount),
            style: `width:${Math.max(((row.amount || 0) / max) * 100, row.count ? 6 : 0)}%`
        }));
    }
    get attentionRows() {
        return (this.summary.attentionRows || []).map((row) => ({
            ...row,
            initial: (row.Demo_Salesperson__c || 'S').charAt(0),
            daysLate: Math.abs(dayDelta(row.Next_Follow_Up_Date__c))
        }));
    }
    get salespeople() {
        return (this.summary.salespeople || []).map((row) => ({
            ...row,
            amount: money(row.quoteValue),
            wonValue: money(row.wonValue)
        }));
    }
    get sourceRows() {
        return (this.summary.sourceRows || [])
            .map((row) => ({ ...row, amount: money(row.amountValue) }))
            .sort((a, b) => b.won - a.won || b.amountValue - a.amountValue);
    }
    openRecord(event) {
        this.dispatchEvent(new CustomEvent('openopportunity', {
            detail: event.currentTarget.dataset.id,
            bubbles: true,
            composed: true
        }));
    }
}
