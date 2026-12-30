import { LightningElement } from 'lwc';
import getOpportunities from '@salesforce/apex/RevenueOperationsController.getOpportunities';

const TITLES = {
    dashboard: 'Executive dashboard',
    pipeline: 'Sales pipeline',
    followup: 'Estimate follow-up center',
    performance: 'Salesperson performance',
    detail: 'Opportunity details'
};

export default class DavistopiaRevenueOps extends LightningElement {
    records = [];
    section = 'dashboard';
    selectedId;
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
            this.records = await getOpportunities();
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
    get navigation() {
        return [
            { id: 'dashboard', label: 'Executive Dashboard' },
            { id: 'pipeline', label: 'Sales Pipeline' },
            { id: 'followup', label: 'Estimate Follow-Up' },
            { id: 'performance', label: 'Salesperson Performance' }
        ].map((item) => ({ ...item, className: this.section === item.id ? 'tab active' : 'tab' }));
    }

    navigate(event) {
        this.section = event.currentTarget.dataset.id;
        this.selectedId = undefined;
    }

    openOpportunity(event) {
        this.selectedId = event.detail;
        this.section = 'detail';
    }

    backToPipeline() {
        this.section = 'pipeline';
        this.selectedId = undefined;
    }
}
