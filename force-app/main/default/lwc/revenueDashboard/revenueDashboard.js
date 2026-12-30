import { LightningElement, api } from 'lwc';
const OPEN_STAGES = ['New Lead', 'Contacted', 'Appointment Scheduled', 'Estimate Sent', 'Follow-Up'];
const QUOTED_STAGES = ['Estimate Sent', 'Follow-Up'];
const money = (value) => new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 }).format(value || 0);
const dayDelta = (date) => Math.floor((new Date(`${date}T00:00:00`) - new Date(new Date().toDateString())) / 86400000);
export default class RevenueDashboard extends LightningElement {
    @api records = [];
    get openRecords() { return this.records.filter((r) => OPEN_STAGES.includes(r.StageName)); }
    get openCount() { return this.openRecords.length; }
    get quotedValue() { return money(this.openRecords.filter((r) => QUOTED_STAGES.includes(r.StageName)).reduce((sum, r) => sum + (r.Amount || 0), 0)); }
    get awaitingRecords() { return this.openRecords.filter((r) => r.Estimate_Sent_Date__c && r.Follow_Up_Status__c !== 'Completed'); }
    get awaitingCount() { return this.awaitingRecords.length; }
    get overdueRecords() { return this.openRecords.filter((r) => r.Next_Follow_Up_Date__c && dayDelta(r.Next_Follow_Up_Date__c) < 0); }
    get overdueCount() { return this.overdueRecords.length; }
    get wonRecords() { return this.records.filter((r) => r.StageName === 'Closed Won'); }
    get lostRecords() { return this.records.filter((r) => r.StageName === 'Closed Lost'); }
    get wonCount() { return this.wonRecords.length; }
    get lostCount() { return this.lostRecords.length; }
    get wonValue() { return money(this.wonRecords.reduce((sum, r) => sum + (r.Amount || 0), 0)); }
    get conversionRate() { const closed = this.wonCount + this.lostCount; return closed ? Math.round((this.wonCount / closed) * 100) : 0; }
    get stageRows() {
        const stages = ['New Lead', 'Contacted', 'Appointment Scheduled', 'Estimate Sent', 'Follow-Up'];
        const sums = stages.map((name) => this.openRecords.filter((r) => r.StageName === name).reduce((sum, r) => sum + (r.Amount || 0), 0));
        const max = Math.max(...sums, 1);
        return stages.map((name, i) => {
            const rows = this.openRecords.filter((r) => r.StageName === name);
            return { name, count: rows.length, amount: money(sums[i]), style: `width:${Math.max((sums[i] / max) * 100, rows.length ? 6 : 0)}%` };
        });
    }
    get attentionRows() {
        return this.overdueRecords.slice(0, 5).map((r) => ({
            ...r, initial: (r.Demo_Salesperson__c || 'S').charAt(0),
            daysLate: Math.abs(dayDelta(r.Next_Follow_Up_Date__c))
        }));
    }
    get salespeople() {
        const names = [...new Set(this.records.map((r) => r.Demo_Salesperson__c || 'Unassigned'))];
        return names.map((name) => {
            const rows = this.records.filter((r) => (r.Demo_Salesperson__c || 'Unassigned') === name);
            const won = rows.filter((r) => r.StageName === 'Closed Won');
            const open = rows.filter((r) => OPEN_STAGES.includes(r.StageName));
            const quoted = open.filter((r) => QUOTED_STAGES.includes(r.StageName));
            return { name, won: won.length, open: open.length, amount: money(quoted.reduce((s, r) => s + (r.Amount || 0), 0)), wonValue: money(won.reduce((s, r) => s + (r.Amount || 0), 0)) };
        });
    }
    get sourceRows() {
        const names = [...new Set(this.records.map((r) => r.LeadSource || 'Not specified'))];
        return names.map((name) => {
            const rows = this.records.filter((r) => (r.LeadSource || 'Not specified') === name);
            return {
                name,
                won: rows.filter((r) => r.StageName === 'Closed Won').length,
                amount: money(rows.filter((r) => QUOTED_STAGES.includes(r.StageName)).reduce((sum, r) => sum + (r.Amount || 0), 0)),
                amountValue: rows.filter((r) => QUOTED_STAGES.includes(r.StageName)).reduce((sum, r) => sum + (r.Amount || 0), 0)
            };
        }).sort((a, b) => b.won - a.won || b.amountValue - a.amountValue);
    }
    get recentRows() {
        return [...this.records].sort((a, b) => (b.Estimate_Sent_Date__c || b.CloseDate || '').localeCompare(a.Estimate_Sent_Date__c || a.CloseDate || '')).slice(0, 5).map((r) => ({
            ...r, activityText: r.StageName === 'Closed Won' || r.StageName === 'Closed Lost' ? `${r.StageName} · ${r.Demo_Salesperson__c}` : `Estimate ${r.Estimate_Sent_Date__c ? 'sent' : 'in progress'} · ${r.Demo_Salesperson__c}`,
            activityDate: r.Estimate_Sent_Date__c || r.CloseDate
        }));
    }
    openRecord(event) { this.dispatchEvent(new CustomEvent('openopportunity', { detail: event.currentTarget.dataset.id, bubbles: true, composed: true })); }
}
