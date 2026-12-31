@IsTest
private class RevenueOperationsControllerTest {
    private static final String SCENARIO_NAME = 'Alder Creek complete AC replacement';
    private static final String SCENARIO_OBJECTION =
        'The customer likes the proposal but wants to compare financing options before making a decision.';

    @TestSetup
    static void setupRecords() {
        Account accountRecord = new Account(Name = 'Alder Creek Residence', Phone = '555-0101');
        insert accountRecord;
        insert new Contact(
            AccountId = accountRecord.Id,
            FirstName = 'Homeowner',
            LastName = 'Demo',
            Email = 'alder-creek@example.invalid'
        );
        Date today = Date.today();
        insert new List<Opportunity>{
            new Opportunity(
                Name = SCENARIO_NAME,
                AccountId = accountRecord.Id,
                StageName = 'Follow-Up',
                CloseDate = today.addDays(30),
                Amount = 12500,
                Estimate_Type__c = 'System Replacement',
                Estimate_Sent_Date__c = today.addDays(-5),
                Next_Follow_Up_Date__c = today.addDays(-3),
                Follow_Up_Status__c = 'Overdue',
                Demo_Salesperson__c = 'Alex Morgan',
                Customer_Objection__c = SCENARIO_OBJECTION,
                LeadSource = 'Web',
                Last_Customer_Contact__c = today.addDays(-7)
            ),
            new Opportunity(
                Name = 'Completed follow-up estimate',
                AccountId = accountRecord.Id,
                StageName = 'Follow-Up',
                CloseDate = today.addDays(20),
                Amount = 3000,
                Estimate_Sent_Date__c = today.addDays(-8),
                Next_Follow_Up_Date__c = today.addDays(-4),
                Follow_Up_Status__c = 'Completed',
                Demo_Salesperson__c = 'Alex Morgan',
                LeadSource = 'Web'
            ),
            new Opportunity(
                Name = 'Estimate missing next date',
                AccountId = accountRecord.Id,
                StageName = 'Estimate Sent',
                CloseDate = today.addDays(25),
                Amount = 5000,
                Estimate_Sent_Date__c = today.addDays(-2),
                Follow_Up_Status__c = 'Not Required',
                Demo_Salesperson__c = 'Jamie Chen',
                LeadSource = 'Employee Referral'
            ),
            new Opportunity(
                Name = 'Future follow-up estimate',
                AccountId = accountRecord.Id,
                StageName = 'Follow-Up',
                CloseDate = today.addDays(40),
                Amount = 7000,
                Estimate_Sent_Date__c = today.addDays(-1),
                Next_Follow_Up_Date__c = today.addDays(4),
                Follow_Up_Status__c = 'Scheduled',
                Demo_Salesperson__c = 'Jamie Chen',
                LeadSource = 'Partner'
            ),
            new Opportunity(
                Name = 'Closed won test system',
                AccountId = accountRecord.Id,
                StageName = 'Closed Won',
                CloseDate = today.addDays(-2),
                Amount = 8000,
                Demo_Salesperson__c = 'Alex Morgan',
                LeadSource = 'Web'
            ),
            new Opportunity(
                Name = 'Closed lost test system',
                AccountId = accountRecord.Id,
                StageName = 'Closed Lost',
                CloseDate = today.addDays(-3),
                Amount = 4000,
                Demo_Salesperson__c = 'Jamie Chen',
                LeadSource = 'Employee Referral'
            )
        };
    }

    @IsTest
    static void returnsSeedScenarioAndExactDashboardAggregates() {
        Opportunity scenario = [
            SELECT Id, Amount, StageName, Estimate_Type__c, Estimate_Sent_Date__c,
                   Next_Follow_Up_Date__c, Follow_Up_Status__c, Demo_Salesperson__c,
                   Customer_Objection__c, AccountId
            FROM Opportunity
            WHERE Name = :SCENARIO_NAME
            LIMIT 1
        ];
        System.assertEquals(12500, scenario.Amount);
        System.assertEquals('Follow-Up', scenario.StageName);
        System.assertEquals('System Replacement', scenario.Estimate_Type__c);
        System.assertEquals(Date.today().addDays(-5), scenario.Estimate_Sent_Date__c);
        System.assertEquals(Date.today().addDays(-3), scenario.Next_Follow_Up_Date__c);
        System.assertEquals('Overdue', scenario.Follow_Up_Status__c);
        System.assertEquals('Alex Morgan', scenario.Demo_Salesperson__c);
        System.assertEquals(SCENARIO_OBJECTION, scenario.Customer_Objection__c);
        System.assertEquals(1, [SELECT COUNT() FROM Contact WHERE AccountId = :scenario.AccountId]);
        Opportunity opened = RevenueOperationsController.getOpportunity(scenario.Id);
        System.assertEquals(SCENARIO_OBJECTION, opened.Customer_Objection__c);
        System.assertEquals(scenario.AccountId, opened.AccountId);

        Boolean foundInRecovery = false;
        for (Opportunity row : RevenueOperationsController.getRecoveryOpportunities()) {
            if (row.Id == scenario.Id) foundInRecovery = true;
        }
        System.assert(foundInRecovery, '$12,500 overdue estimate must appear in Revenue Recovery.');

        Map<String, Object> summary = RevenueOperationsController.getRevenueSummary();
        System.assertEquals(4, (Integer)summary.get('openCount'));
        System.assertEquals(27500, (Decimal)summary.get('quotedValue'));
        System.assertEquals(1, (Integer)summary.get('overdueCount'));
        System.assertEquals(12500, (Decimal)summary.get('overdueValue'));
        System.assertEquals(1, (Integer)summary.get('missingFollowUpCount'));
        System.assertEquals(5000, (Decimal)summary.get('missingFollowUpValue'));
        System.assertEquals(3, (Integer)summary.get('activeEstimateCount'));
        System.assertEquals(24500, (Decimal)summary.get('activeEstimateValue'));
        System.assertEquals(1, (Integer)summary.get('wonCount'));
        System.assertEquals(8000, (Decimal)summary.get('wonValue'));
        System.assertEquals(1, (Integer)summary.get('lostCount'));
        System.assertEquals(50, (Integer)summary.get('conversionRate'));

        Boolean foundInAlexQueue = false;
        for (Opportunity row : RevenueOperationsController.getSalespersonQueue('assigned:Alex Morgan')) {
            if (row.Id == scenario.Id) foundInAlexQueue = true;
            System.assertNotEquals('Jamie Chen', row.Demo_Salesperson__c);
        }
        System.assert(foundInAlexQueue, 'The estimate must appear in the correct salesperson queue.');

        Map<String, Object> alex;
        for (Map<String, Object> rep : (List<Map<String, Object>>)summary.get('salespeople')) {
            if ((String)rep.get('name') == 'Alex Morgan') alex = rep;
        }
        System.assertNotEquals(null, alex);
        System.assertEquals(15500, (Decimal)alex.get('quoteValue'));
        System.assertEquals(12500, (Decimal)alex.get('outstandingValue'));
        System.assertEquals(1, (Integer)alex.get('overdue'));
    }

    @IsTest
    static void contactLoggingIsIdempotentAndDoesNotCompleteFollowUp() {
        Opportunity scenario = [SELECT Id FROM Opportunity WHERE Name = :SCENARIO_NAME LIMIT 1];
        String requestKey = 'contact-test-request-0001';
        Test.startTest();
        Id firstTaskId = RevenueOperationsController.recordCustomerContact(
            scenario.Id, Date.today(), 'Connected', 'Reviewed financing options.', requestKey
        );
        Id repeatedTaskId = RevenueOperationsController.recordCustomerContact(
            scenario.Id, Date.today(), 'Connected', 'Reviewed financing options.', requestKey
        );
        Test.stopTest();

        System.assertEquals(firstTaskId, repeatedTaskId);
        System.assertEquals(1, [
            SELECT COUNT() FROM Task WHERE Revenue_Operations_Request_Key__c = :requestKey
        ]);
        Task activity = [
            SELECT Status, ActivityDate, Description, OwnerId, WhoId, Revenue_Operations_Action__c
            FROM Task WHERE Id = :firstTaskId
        ];
        System.assertEquals('Completed', activity.Status);
        System.assertEquals(Date.today(), activity.ActivityDate);
        System.assert(activity.Description.contains('Outcome: Connected'));
        System.assertEquals('Customer Contact', activity.Revenue_Operations_Action__c);
        System.assertEquals((Id)UserInfo.getUserId(), activity.OwnerId);
        System.assertNotEquals(null, activity.WhoId, 'The task should link to the valid account Contact.');
        Opportunity otherOpportunity = [
            SELECT Id, Last_Customer_Contact__c
            FROM Opportunity
            WHERE Name = 'Future follow-up estimate'
            LIMIT 1
        ];
        try {
            RevenueOperationsController.recordCustomerContact(
                otherOpportunity.Id, Date.today(), 'Connected', 'Different opportunity.', requestKey
            );
            System.assert(false, 'A request key cannot be replayed for another opportunity.');
        } catch (AuraHandledException expected) {
            System.assert(expected.getMessage().contains('different action'));
        }
        System.assertEquals(null, [
            SELECT Last_Customer_Contact__c FROM Opportunity WHERE Id = :otherOpportunity.Id
        ].Last_Customer_Contact__c);
        Opportunity updated = [
            SELECT Last_Customer_Contact__c, Follow_Up_Status__c, Next_Follow_Up_Date__c
            FROM Opportunity WHERE Id = :scenario.Id
        ];
        System.assertEquals(Date.today(), updated.Last_Customer_Contact__c);
        System.assertEquals('Overdue', updated.Follow_Up_Status__c);
        System.assertEquals(Date.today().addDays(-3), updated.Next_Follow_Up_Date__c);
    }

    @IsTest
    static void schedulingIsIdempotentAndCompletingTaskDoesNotRecordContact() {
        Opportunity scenario = [
            SELECT Id, Last_Customer_Contact__c FROM Opportunity WHERE Name = :SCENARIO_NAME LIMIT 1
        ];
        Date nextDate = Date.today().addDays(2);
        String requestKey = 'schedule-test-request-0001';
        Test.startTest();
        Id firstTaskId = RevenueOperationsController.scheduleFollowUp(scenario.Id, nextDate, requestKey);
        Id repeatedTaskId = RevenueOperationsController.scheduleFollowUp(scenario.Id, nextDate, requestKey);
        RevenueOperationsController.completeFollowUpTask(firstTaskId);
        RevenueOperationsController.completeFollowUpTask(firstTaskId);
        Test.stopTest();

        System.assertEquals(firstTaskId, repeatedTaskId);
        System.assertEquals(1, [SELECT COUNT() FROM Task WHERE Id = :firstTaskId]);
        Task scheduled = [
            SELECT Status, OwnerId, WhoId, Revenue_Operations_Action__c
            FROM Task WHERE Id = :firstTaskId
        ];
        System.assertEquals('Completed', scheduled.Status);
        System.assertEquals('Follow-Up', scheduled.Revenue_Operations_Action__c);
        System.assertEquals((Id)UserInfo.getUserId(), scheduled.OwnerId);
        System.assertNotEquals(null, scheduled.WhoId);
        Opportunity updated = [
            SELECT Follow_Up_Status__c, Next_Follow_Up_Date__c, Last_Customer_Contact__c
            FROM Opportunity WHERE Id = :scenario.Id
        ];
        System.assertEquals('Completed', updated.Follow_Up_Status__c);
        System.assertEquals(null, updated.Next_Follow_Up_Date__c);
        System.assertEquals(scenario.Last_Customer_Contact__c, updated.Last_Customer_Contact__c);
    }

    @IsTest
    static void salespersonCountsAndValuesIncludeRowsBeyondQueueLimit() {
        Account accountRecord = [SELECT Id FROM Account WHERE Name = 'Alder Creek Residence' LIMIT 1];
        Date today = Date.today();
        List<Opportunity> additionalEstimates = new List<Opportunity>();
        for (Integer i = 0; i < 12; i++) {
            additionalEstimates.add(new Opportunity(
                Name = 'Queue limit estimate ' + i,
                AccountId = accountRecord.Id,
                StageName = 'Follow-Up',
                CloseDate = today.addDays(30),
                Amount = 1000,
                Estimate_Sent_Date__c = today.addDays(-1),
                Next_Follow_Up_Date__c = today.addDays(1),
                Follow_Up_Status__c = 'Scheduled',
                Demo_Salesperson__c = 'Jamie Chen'
            ));
        }
        insert additionalEstimates;

        List<Opportunity> queue = RevenueOperationsController.getSalespersonQueue('assigned:Jamie Chen');
        System.assertEquals(10, queue.size(), 'The row queue is intentionally capped at 10.');
        Map<String, Object> summary = RevenueOperationsController.getRevenueSummary();
        Map<String, Object> jamie;
        for (Map<String, Object> rep : (List<Map<String, Object>>)summary.get('salespeople')) {
            if ((String)rep.get('name') == 'Jamie Chen') jamie = rep;
        }
        System.assertNotEquals(null, jamie);
        System.assertEquals(14, (Integer)jamie.get('outstanding'));
        System.assertEquals(24000, (Decimal)jamie.get('outstandingValue'));
    }

    @IsTest
    static void closedOpportunitiesAreNotRecoveredOrActionable() {
        Opportunity closedWon = [
            SELECT Id FROM Opportunity WHERE Name = 'Closed won test system' LIMIT 1
        ];
        Map<String, Object> summary = RevenueOperationsController.getRevenueSummary();
        System.assertEquals(1, (Integer)summary.get('wonCount'));
        for (Opportunity row : RevenueOperationsController.getRecoveryOpportunities()) {
            System.assertNotEquals(closedWon.Id, row.Id);
        }
        try {
            RevenueOperationsController.scheduleFollowUp(
                closedWon.Id, Date.today().addDays(1), 'closed-task-request-0001'
            );
            System.assert(false, 'Scheduling on a closed opportunity must fail.');
        } catch (AuraHandledException expected) {
            System.assert(expected.getMessage().contains('Closed opportunities'));
        }
        Task staleFollowUp = new Task(
            WhatId = closedWon.Id,
            OwnerId = UserInfo.getUserId(),
            Subject = 'Call',
            ActivityDate = Date.today(),
            Status = 'Not Started',
            Priority = 'Normal',
            Revenue_Operations_Action__c = 'Follow-Up'
        );
        insert staleFollowUp;
        RevenueOperationsController.completeFollowUpTask(staleFollowUp.Id);
        System.assertEquals('Completed', [SELECT Status FROM Task WHERE Id = :staleFollowUp.Id].Status);
        System.assertEquals('Not Required', [
            SELECT Follow_Up_Status__c FROM Opportunity WHERE Id = :closedWon.Id
        ].Follow_Up_Status__c);
    }
}
