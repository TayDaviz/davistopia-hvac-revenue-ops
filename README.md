# Davistopia HVAC Revenue Operations

Salesforce DX demonstration application for Summit Climate Solutions, a fictional HVAC contractor. The app focuses on quote follow-up, pipeline visibility, sales ownership, and lost-opportunity learning. It is not a standalone CRM and does not promise a revenue lift.

## What is included

- Salesforce DX source under `force-app/main/default`, API version 66.0.
- A Lightning app tab that hosts a responsive LWC application: Executive Command Center, stage pipeline, Revenue Recovery Center, Salesperson Workspace, and opportunity detail.
- The Executive Command Center summarizes live pipeline, closed outcomes, overdue work, salesperson totals, and lead-source performance. Revenue Recovery highlights overdue estimate count and value with follow-up actions; Salesperson Workspace offers a rep-filtered, prioritized estimate queue alongside team comparisons.
- Opportunity custom fields for follow-up, estimate type, lost reason, last contact, estimate date, objection notes, plus `Demo_Salesperson__c` for fictional reporting independent of org user count.
- Apex read/action controller, aggregate dashboard summaries, and focused Apex tests.
- Record-triggered before-save Flow to derive follow-up status on record create/edit and remove closed opportunities from the active queue.
- Daily scheduled Flow to refresh follow-up aging after dates cross midnight.
- Exact seven-stage Opportunity picklist values.
- A rerunnable anonymous Apex seed script for 20 fictional Accounts, up to 20 fictional Contacts, 4 Salesforce Leads, and 28 Opportunities.
- Permission set for demo object, field, Apex, and task access.

The UI derives KPI and comparison totals from USER_MODE Salesforce aggregate queries. The salesperson labels are deliberately not User lookups; seeded opportunities remain reportable in orgs that only have one available Salesforce user. Salesforce `OwnerId` remains the task assignee. The seed includes the $12,500 overdue Alder Creek system-replacement estimate used in the demo.

### Metric definitions

- **Open quoted pipeline:** sum of `Opportunity.Amount` for records in the open `Estimate Sent` or `Follow-Up` stages. Closed opportunities are excluded.
- **Won revenue:** sum of `Opportunity.Amount` for `Closed Won` opportunities. This is closed-won pipeline value, not a recognized-accounting-revenue calculation.
- **Estimate-to-sale conversion:** count of `Closed Won` opportunities divided by all `Closed Won` plus `Closed Lost` opportunities.
- **Overdue estimate value:** sum of Amount for open opportunities with an estimate-sent date, not marked Completed, and a next follow-up date before today.
- **Missing follow-up count:** count of open, estimate-sent, not-completed opportunities with no next follow-up date.

Summary metrics aggregate all records visible under the user's sharing and field permissions. Opportunity worklists display at most 500 rows ordered by follow-up date; salesperson action queues show the top 10 rows, while their counts and amounts summarize the full filtered set. Opportunity detail shows up to 100 recent related Tasks. These presentation limits do not truncate the aggregate metrics.

## Prerequisites and deploy

Use a Salesforce org with Lightning Experience, permission to deploy metadata and run Apex tests, and Salesforce CLI (`sf`). No org was authenticated from this workspace, so deployment has not been run here.

```bash
sf org login web --alias davistopia-demo
sf project deploy start --target-org davistopia-demo --source-dir force-app
sf org assign permset --target-org davistopia-demo --name Revenue_Operations_Demo
sf apex run --target-org davistopia-demo --file scripts/apex/seedSummitClimate.apex
sf apex run test --target-org davistopia-demo --tests RevenueOperationsControllerTest --result-format human --wait 10
```

In App Launcher, open **Davistopia Revenue Operations**. Add the Revenue Operations tab to users' navigation if it is not already visible. The app tab is also directly available in the App Launcher.

### Org-specific notes

- Stage metadata deploys seven opportunity stage values with demo probabilities. If the destination org has other sales processes, review the impact of its existing Opportunity stages and Sales Processes before deployment.
- The seed script updates matching Account and Opportunity names. Run it in an empty demo org or with the named fictional demo records only; the fixed demo record names are used for rerun matching. It only creates a contact where the account has none.
- The permission set does not grant record visibility beyond the org's sharing model. Grant it only to intended demo users; make demo Accounts and Opportunities visible through the org's normal sharing configuration.
- The daily Flow is delivered as Draft. Review its deployment start date and org-local schedule, then activate it in a target org.
- The app uses Lightning platform components and standard SLDS conventions; no third-party package is required.

## Follow-up automation

`Opportunity_Follow_Up_Status` is a before-save record-triggered Flow. It sets:

- closed stage → `Not Required`
- future next date → `Scheduled`
- today → `Due`
- past date → `Overdue`
- cleared date → `Not Required`, except an explicit `Completed` status

`Opportunity_Daily_Follow_Up_Aging` is delivered as a Draft scheduled-start Flow for open Opportunities with a next follow-up date that are not Completed. When activated, it sets the status to `Due`, `Overdue`, or `Scheduled` based on the run date. Review its schedule start date and org timezone before activation. The record-triggered Flow remains responsible for create/edit and closed-record handling; neither Flow creates Tasks.

Contact logging creates a completed Task with the contact date/outcome and updates `Last_Customer_Contact__c`. Scheduling updates the Opportunity and creates an open Task assigned to its Salesforce owner. Completing a Task changes the Task status and marks the Opportunity follow-up Completed only when that Task date matches the current next follow-up date; Task completion does not record a customer contact. Unique request keys, same-date Task reuse, and UI submission guards prevent repeated submissions from creating duplicate activities.

## Reports and dashboard setup

The shipped dashboard is a live LWC dashboard whose aggregate figures are computed from the Opportunity query. The repo does not provision native Salesforce Report/Dashboard metadata because report folders, report type availability, stage names, and sharing are org-specific. To create native reports in the target org, use the standard **Opportunities** report type and save these in a shared `Revenue Operations` folder:

| Report | Filters / grouping |
|---|---|
| Open Sales Pipeline | Stage not equal Closed Won and Closed Lost; group by Stage, then Demo Salesperson; sum Amount |
| Estimates Awaiting Follow-Up | Estimate Sent Date not blank; Stage not closed; group by Follow-Up Status |
| Overdue Follow-Ups | Stage not closed; Next Follow-Up Date before TODAY; group by salesperson |
| Salesperson Performance | group by Demo Salesperson, then Stage; summarize Amount |
| Closed-Won Revenue | Stage = Closed Won; summarize Amount by Close Date and salesperson |
| Lost Opportunity Analysis | Stage = Closed Lost; group by Lost Reason and Lead Source |
| Lead Source Performance | group by Lead Source and Stage; summarize Amount |

Add report charts for pipeline by stage, closed-won value by salesperson, lost reason, and source. These standard reports can be added to a native Salesforce Dashboard after deploy; the app's built-in visuals work without report creation.

## Five-minute demo script

1. **0:00–0:45 — Owner view.** Open Executive Command Center. Point out open deal count, quoted pipeline, won value, and the conversion definition (closed won divided by all closed outcomes), all calculated from the fictional opportunities.
2. **0:45–1:30 — Revenue risk.** Review Needs Attention. Pick one overdue opportunity and name the salesperson, customer, amount, and days late. Revenue Recovery Center also summarizes overdue estimate value; this is visibility and process control, not a guaranteed revenue outcome.
3. **1:30–2:15 — Stage and ownership.** Open Sales Pipeline, filter a demo salesperson, and search a customer. Show that each estimate has an amount and follow-up cue, and compare stage concentration.
4. **2:15–3:30 — Work one estimate.** Open an overdue estimate. Review customer objection, HVAC type, lead source, contact date, and lost reason context. Update notes, create a follow-up Task, and schedule the next date. The record is saved to Salesforce.
5. **3:30–4:20 — Follow-up management.** Open Revenue Recovery Center, switch overdue / due today / scheduled, then open an estimate to complete an existing Task or schedule the next action. Explain completed and closed opportunities leave the active queue.
6. **4:20–5:00 — Accountability.** Review the Salesperson Workspace action queue and comparison, then close with: “Your business may already have a CRM or field-service platform. The question is whether your sales process is configured properly, your estimates are being followed up on, and management can see where revenue is being lost.”

## Validation and known boundaries

- Salesforce deployment, Apex compilation/test execution, Flow activation, and UI verification require Salesforce CLI plus an authenticated target org.
- The app's custom activity panel shows the latest 100 related Tasks visible to the user; it does not include Salesforce Events.
- Native report and dashboard metadata is not provisioned; report definitions and setup are provided above.
- Mobile layouts are responsive, but this custom app tab is intended primarily for Lightning desktop/tablet use.
