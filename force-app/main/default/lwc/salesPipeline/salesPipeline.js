import { LightningElement, api } from 'lwc';
const STAGES = ['New Lead', 'Contacted', 'Appointment Scheduled', 'Estimate Sent', 'Follow-Up', 'Closed Won', 'Closed Lost'];
const money = (value) => new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 }).format(value || 0);
const dayDelta = (date) => {
    const now = new Date();
    const today = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate());
    return Math.round((Date.parse(`${date}T00:00:00Z`) - today) / 86400000);
};
export default class SalesPipeline extends LightningElement {
    @api records = [];
    searchText = '';
    selectedRep = 'all';
    selectedStage = 'all';
    get repOptions() { return [{ label: 'All salespeople', value: 'all' }, ...[...new Set(this.records.map((r) => r.Demo_Salesperson__c).filter(Boolean))].sort().map((name) => ({ label: name, value: name }))]; }
    get stageNames() {
        const present = new Set(this.records.map((record) => record.StageName).filter(Boolean));
        return [
            ...STAGES,
            ...[...present].filter((name) => !STAGES.includes(name)).sort()
        ];
    }
    get stageOptions() { return [{ label: 'All stages', value: 'all' }, ...this.stageNames.map((name) => ({ label: name, value: name }))]; }
    get filteredRecords() {
        const needle = this.searchText.toLowerCase();
        return this.records.filter((r) => (!needle || `${r.Name} ${r.Account?.Name || ''}`.toLowerCase().includes(needle)) && (this.selectedRep === 'all' || r.Demo_Salesperson__c === this.selectedRep) && (this.selectedStage === 'all' || r.StageName === this.selectedStage));
    }
    get columns() {
        const colors = ['#88a8ac', '#65a3a0', '#4b9d91', '#309b85', '#23836f', '#3e8b67', '#b95a4d'];
        return this.stageNames.map((name, i) => {
            const rows = this.filteredRecords.filter((r) => r.StageName === name).map((r) => {
                const delta = r.Next_Follow_Up_Date__c ? dayDelta(r.Next_Follow_Up_Date__c) : null;
                return {
                    ...r, amountLabel: money(r.Amount), followUpLabel: r.Next_Follow_Up_Date__c ? `Next ${r.Next_Follow_Up_Date__c}` : 'No date',
                    followUpText: delta !== null && delta < 0 && !r.IsClosed ? `${Math.abs(delta)} days overdue` : r.Follow_Up_Status__c || 'No follow-up',
                    followUpClass: delta !== null && delta < 0 && !r.IsClosed ? 'status overdue' : 'status'
                };
            });
            return { name, records: rows, count: rows.length, amount: money(rows.reduce((sum, r) => sum + (r.Amount || 0), 0)), color: `background:${colors[i % colors.length]}` };
        });
    }
    handleSearch(event) { this.searchText = event.target.value || ''; }
    handleRep(event) { this.selectedRep = event.detail.value; }
    handleStage(event) { this.selectedStage = event.detail.value; }
    openRecord(event) { this.dispatchEvent(new CustomEvent('openopportunity', { detail: event.currentTarget.dataset.id, bubbles: true, composed: true })); }
}
