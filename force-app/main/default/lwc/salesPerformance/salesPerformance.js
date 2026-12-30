import { LightningElement, api } from 'lwc';
const OPEN = ['New Lead', 'Contacted', 'Appointment Scheduled', 'Estimate Sent', 'Follow-Up'];
const QUOTED = ['Estimate Sent', 'Follow-Up'];
const money = (v) => new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 }).format(v || 0);
const dayDelta = (date) => Math.floor((new Date(`${date}T00:00:00`) - new Date(new Date().toDateString())) / 86400000);
export default class SalesPerformance extends LightningElement {
    @api records = [];
    get rawRows() {
        return [...new Set(this.records.map((r) => r.Demo_Salesperson__c || 'Unassigned'))].map((name) => {
            const assigned = this.records.filter((r) => (r.Demo_Salesperson__c || 'Unassigned') === name);
            const won = assigned.filter((r) => r.StageName === 'Closed Won');
            const lost = assigned.filter((r) => r.StageName === 'Closed Lost');
            const open = assigned.filter((r) => OPEN.includes(r.StageName));
            const estimates = assigned.filter((r) => r.Estimate_Sent_Date__c);
            const outstanding = estimates.filter((r) => OPEN.includes(r.StageName) && r.Follow_Up_Status__c !== 'Completed');
            const overdue = outstanding.filter((r) => r.Next_Follow_Up_Date__c && dayDelta(r.Next_Follow_Up_Date__c) < 0);
            return { name, assigned: assigned.length, won: won.length, lost: lost.length, open, wonValue: won.reduce((s, r) => s + (r.Amount || 0), 0), quoteValue: open.filter((r) => QUOTED.includes(r.StageName)).reduce((s, r) => s + (r.Amount || 0), 0), estimates: estimates.length, outstanding: outstanding.length, overdue: overdue.length, conversion: won.length + lost.length ? Math.round((won.length / (won.length + lost.length)) * 100) : 0 };
        });
    }
    get teamQuoted() { return money(this.rawRows.reduce((s, r) => s + r.quoteValue, 0)); }
    get rows() {
        const max = Math.max(...this.rawRows.map((r) => r.quoteValue), 1);
        return this.rawRows.map((r) => ({ ...r, initials: r.name.split(' ').map((part) => part[0]).join('').slice(0, 2), quoted: money(r.quoteValue), wonValue: money(r.wonValue), barStyle: `width:${Math.max((r.quoteValue / max) * 100, r.quoteValue ? 4 : 0)}%` }));
    }
}
