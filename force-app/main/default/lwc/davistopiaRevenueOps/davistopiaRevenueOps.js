import { LightningElement } from 'lwc';
import getOpportunities from '@salesforce/apex/RevenueOperationsController.getOpportunities';
import getRecoveryOpportunities from '@salesforce/apex/RevenueOperationsController.getRecoveryOpportunities';
import getOpportunity from '@salesforce/apex/RevenueOperationsController.getOpportunity';
import getRevenueSummary from '@salesforce/apex/RevenueOperationsController.getRevenueSummary';

const TITLES = {
    dashboard: 'Executive Command Center',
    pipeline: 'Sales pipeline',
    followup: 'Revenue Recovery Center',
    performance: 'Salesperson Workspace',
    detail: 'Opportunity details'
};

export default class DavistopiaRevenueOps extends LightningElement {
    records = [];
    recoveryRecords = [];
    summary = {};
    section = 'dashboard';
    selectedId;
    selectedOpportunity;
    previousSection = 'pipeline';
    loading = true;
    error;
    refreshVersion = 0;

    connectedCallback() {
        this.refresh();
    }

    async refresh() {
        this.loading = true;
        this.error = undefined;
        try {
            const requests = [
                getOpportunities(),
                getRevenueSummary(),
                getRecoveryOpportunities()
            ];
            if (this.selectedId) requests.push(getOpportunity({ opportunityId: this.selectedId }));
            const [records, summary, recoveryRecords, selectedOpportunity] = await Promise.all(requests);
            this.records = records;
            this.summary = summary;
            this.recoveryRecords = recoveryRecords;
            if (this.selectedId) this.selectedOpportunity = selectedOpportunity;
            this.refreshVersion += 1;
        } catch (e) {
            this.error = e?.body?.message || 'Revenue data could not be loaded. Check access to Opportunities and the Revenue Operations controller.';
        } finally {
            this.loading = false;
        }
    }

    get pageTitle() { return TITLES[this.section] || TITLES.dashboard; }
    get isDashboard() { return this.section === 'dashboard'; }
    get isPipeline() { return this.section === 'pipeline'; }
    get isFollowUp() { return this.section === 'followup'; }
    get isPerformance() { return this.section === 'performance'; }
    get isDetail() { return this.section === 'detail'; }
    get hasRecordLimit() { return this.summary.totalRecordCount > this.records.length; }
    get hiddenRecordCount() { return this.summary.totalRecordCount - this.records.length; }
    get navigation() {
        return [
            { id: 'dashboard', label: 'Executive Command Center' },
            { id: 'pipeline', label: 'Sales Pipeline' },
            { id: 'followup', label: 'Revenue Recovery Center' },
            { id: 'performance', label: 'Salesperson Workspace' }
        ].map((item) => ({ ...item, className: this.section === item.id ? 'tab active' : 'tab' }));
    }

    navigate(event) {
        this.section = event.currentTarget.dataset.id;
        this.selectedId = undefined;
        this.selectedOpportunity = undefined;
    }

    async openOpportunity(event) {
        this.selectedId = event.detail;
        this.previousSection = this.section === 'detail' ? this.previousSection : this.section;
        this.section = 'detail';
        this.error = undefined;
        this.selectedOpportunity = undefined;
        this.loading = true;
        try {
            this.selectedOpportunity = await getOpportunity({ opportunityId: this.selectedId });
        } catch (error) {
            this.error = error?.body?.message || 'This opportunity could not be opened. Check record access.';
        } finally {
            this.loading = false;
        }
    }

    backToPipeline() {
        this.section = this.previousSection || 'pipeline';
        this.selectedId = undefined;
        this.selectedOpportunity = undefined;
    }
}
