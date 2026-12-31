public with sharing class RevenueOperationsController {
    private static final Set<String> CLOSED_STAGES = new Set<String>{ 'Closed Won', 'Closed Lost' };
    private static final Set<String> QUOTED_STAGES = new Set<String>{ 'Estimate Sent', 'Follow-Up' };
    private static final Set<String> CONTACT_OUTCOMES = new Set<String>{
        'Connected', 'Left voicemail', 'No answer', 'Customer requested callback', 'Other'
    };
    private static final Integer MAX_OPPORTUNITY_ROWS = 500;
    private static final Decimal ZERO = Decimal.valueOf('0');

    @AuraEnabled
    public static List<Opportunity> getOpportunities() {
        return [
            SELECT Id, Name, AccountId, Account.Name, Amount, StageName, IsClosed, CloseDate,
                   LeadSource, Next_Follow_Up_Date__c, Follow_Up_Status__c,
                   Estimate_Type__c, Lost_Reason__c, Last_Customer_Contact__c,
                   Estimate_Sent_Date__c, Demo_Salesperson__c
            FROM Opportunity
            WITH USER_MODE
            ORDER BY Next_Follow_Up_Date__c ASC NULLS LAST, CloseDate DESC, Id
            LIMIT :MAX_OPPORTUNITY_ROWS
        ];
    }

    @AuraEnabled
    public static Opportunity getOpportunity(Id opportunityId) {
        if (opportunityId == null) {
            throw new AuraHandledException('Choose an opportunity to open.');
        }
        return [
            SELECT Id, Name, AccountId, Account.Name, Amount, StageName, CloseDate,
                   Owner.Name, OwnerId, LeadSource, Next_Follow_Up_Date__c, Follow_Up_Status__c,
                   Estimate_Type__c, Lost_Reason__c, Last_Customer_Contact__c,
                   Estimate_Sent_Date__c, Customer_Objection__c, Demo_Salesperson__c,
                   Account.Phone, Account.BillingStreet, Account.BillingCity,
                   Account.BillingState, Account.BillingPostalCode
            FROM Opportunity
            WHERE Id = :opportunityId
            WITH USER_MODE
            LIMIT 1
        ];
    }

    @AuraEnabled
    public static List<Opportunity> getRecoveryOpportunities() {
        return [
            SELECT Id, Name, AccountId, Account.Name, Amount, StageName, CloseDate,
                   LeadSource, Next_Follow_Up_Date__c, Follow_Up_Status__c,
                   Estimate_Type__c, Lost_Reason__c, Last_Customer_Contact__c,
                   Estimate_Sent_Date__c, Demo_Salesperson__c
            FROM Opportunity
            WHERE IsClosed = false
              AND Estimate_Sent_Date__c != null
              AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != 'Completed')
            WITH USER_MODE
            ORDER BY Next_Follow_Up_Date__c ASC NULLS LAST, Amount DESC, Id
            LIMIT :MAX_OPPORTUNITY_ROWS
        ];
    }

    @AuraEnabled
    public static List<Opportunity> getSalespersonQueue(String salespersonFilter) {
        if (salespersonFilter == 'unassigned:') {
            return [
                SELECT Id, Name, Account.Name, Amount, StageName, Demo_Salesperson__c,
                       Estimate_Sent_Date__c, Next_Follow_Up_Date__c, Follow_Up_Status__c
                FROM Opportunity
                WHERE IsClosed = false
                  AND Estimate_Sent_Date__c != null
                  AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != 'Completed')
                  AND Demo_Salesperson__c = null
                WITH USER_MODE
                ORDER BY Next_Follow_Up_Date__c ASC NULLS LAST, Amount DESC, Id
                LIMIT 10
            ];
        }
        if (String.isBlank(salespersonFilter) || salespersonFilter == 'all') {
            return [
                SELECT Id, Name, Account.Name, Amount, StageName, Demo_Salesperson__c,
                       Estimate_Sent_Date__c, Next_Follow_Up_Date__c, Follow_Up_Status__c
                FROM Opportunity
                WHERE IsClosed = false
                  AND Estimate_Sent_Date__c != null
                  AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != 'Completed')
                WITH USER_MODE
                ORDER BY Next_Follow_Up_Date__c ASC NULLS LAST, Amount DESC, Id
                LIMIT 10
            ];
        }
        if (!salespersonFilter.startsWith('assigned:')) {
            throw new AuraHandledException('Choose a valid salesperson queue.');
        }
        String salespersonName = salespersonFilter.substring(9);
        return [
            SELECT Id, Name, Account.Name, Amount, StageName, Demo_Salesperson__c,
                   Estimate_Sent_Date__c, Next_Follow_Up_Date__c, Follow_Up_Status__c
            FROM Opportunity
            WHERE IsClosed = false
              AND Estimate_Sent_Date__c != null
              AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != 'Completed')
              AND Demo_Salesperson__c = :salespersonName
            WITH USER_MODE
            ORDER BY Next_Follow_Up_Date__c ASC NULLS LAST, Amount DESC, Id
            LIMIT 10
        ];
    }

    @AuraEnabled
    public static Map<String, Object> getRevenueSummary() {
        Date today = Date.today();
        Integer totalRecordCount = [SELECT COUNT() FROM Opportunity WITH USER_MODE];
        Map<String, Map<String, Object>> stageData = new Map<String, Map<String, Object>>();
        for (AggregateResult result : [
            SELECT StageName, IsClosed, COUNT(Id) rowCount, SUM(Amount) totalAmount
            FROM Opportunity
            WITH USER_MODE
            GROUP BY StageName, IsClosed
        ]) {
            String stage = (String)result.get('StageName');
            stageData.put(stage, new Map<String, Object>{
                'name' => stage,
                'closed' => (Boolean)result.get('IsClosed'),
                'count' => (Integer)result.get('rowCount'),
                'amount' => decimalOrZero(result.get('totalAmount'))
            });
        }

        List<Map<String, Object>> stageRows = new List<Map<String, Object>>();
        Integer openCount = 0;
        Integer wonCount = 0;
        Integer lostCount = 0;
        Decimal quotedPipeline = 0;
        Decimal wonRevenue = 0;
        for (Map<String, Object> row : stageData.values()) {
            String stage = (String)row.get('name');
            Boolean closed = (Boolean)row.get('closed');
            Integer count = (Integer)row.get('count');
            Decimal amount = (Decimal)row.get('amount');
            stageRows.add(row);
            if (!closed) {
                openCount += count;
            }
            if (!closed && QUOTED_STAGES.contains(stage)) {
                quotedPipeline += amount;
            }
            if (stage == 'Closed Won') {
                wonCount = count;
                wonRevenue = amount;
            } else if (stage == 'Closed Lost') {
                lostCount = count;
            }
        }

        Map<String, Map<String, Object>> repsByName = new Map<String, Map<String, Object>>();
        for (AggregateResult result : [
            SELECT Demo_Salesperson__c, StageName, IsClosed, COUNT(Id) rowCount, SUM(Amount) totalAmount
            FROM Opportunity
            WITH USER_MODE
            GROUP BY Demo_Salesperson__c, StageName, IsClosed
        ]) {
            String rep = (String)result.get('Demo_Salesperson__c');
            String repKey = repKey(rep);
            if (!repsByName.containsKey(repKey)) {
                repsByName.put(repKey, new Map<String, Object>{
                    'name' => String.isBlank(rep) ? 'Unassigned' : rep,
                    'filterValue' => repKey, 'assigned' => 0, 'won' => 0, 'lost' => 0,
                    'open' => 0, 'wonValue' => ZERO, 'quoteValue' => ZERO,
                    'estimates' => 0, 'outstanding' => 0, 'outstandingValue' => ZERO,
                    'overdue' => 0, 'conversion' => 0
                });
            }
            Map<String, Object> repRow = repsByName.get(repKey);
            Integer count = (Integer)result.get('rowCount');
            Decimal amount = decimalOrZero(result.get('totalAmount'));
            String stage = (String)result.get('StageName');
            Boolean closed = (Boolean)result.get('IsClosed');
            repRow.put('assigned', (Integer)repRow.get('assigned') + count);
            if (stage == 'Closed Won') {
                repRow.put('won', count);
                repRow.put('wonValue', amount);
            } else if (stage == 'Closed Lost') {
                repRow.put('lost', count);
            } else if (!closed) {
                repRow.put('open', (Integer)repRow.get('open') + count);
                if (QUOTED_STAGES.contains(stage)) {
                    repRow.put('quoteValue', (Decimal)repRow.get('quoteValue') + amount);
                }
            }
        }

        for (AggregateResult result : [
            SELECT Demo_Salesperson__c, COUNT(Id) rowCount
            FROM Opportunity
            WHERE Estimate_Sent_Date__c != null
            WITH USER_MODE
            GROUP BY Demo_Salesperson__c
        ]) {
            Map<String, Object> row = repsByName.get(repKey(result.get('Demo_Salesperson__c')));
            if (row != null) {
                row.put('estimates', (Integer)result.get('rowCount'));
            }
        }

        List<Map<String, Object>> activeEstimates = aggregateByRep(
            'IsClosed = false AND Estimate_Sent_Date__c != null ' +
            'AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != \'Completed\')'
        );
        List<Map<String, Object>> overdueEstimates = aggregateByRep(
            'IsClosed = false AND Estimate_Sent_Date__c != null ' +
            'AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != \'Completed\') ' +
            'AND Next_Follow_Up_Date__c < :today'
        );
        for (Map<String, Object> row : activeEstimates) {
            Map<String, Object> rep = repsByName.get((String)row.get('name'));
            if (rep != null) {
                rep.put('outstanding', row.get('count'));
                rep.put('outstandingValue', row.get('amount'));
            }
        }
        for (Map<String, Object> row : overdueEstimates) {
            Map<String, Object> rep = repsByName.get((String)row.get('name'));
            if (rep != null) {
                rep.put('overdue', row.get('count'));
            }
        }

        List<Map<String, Object>> repRows = new List<Map<String, Object>>();
        for (Map<String, Object> row : repsByName.values()) {
            Integer closed = (Integer)row.get('won') + (Integer)row.get('lost');
            row.put('conversion', closed == 0 ? 0 : Integer.valueOf(String.valueOf(Math.round(
                ((Decimal)(Integer)row.get('won') / closed) * 100
            ))));
            repRows.add(row);
        }
        Map<String, Map<String, Object>> sourcesByName = new Map<String, Map<String, Object>>();
        for (AggregateResult result : [
            SELECT LeadSource, StageName, COUNT(Id) rowCount, SUM(Amount) totalAmount
            FROM Opportunity
            WITH USER_MODE
            GROUP BY LeadSource, StageName
        ]) {
            String source = (String)result.get('LeadSource');
            String key = String.isBlank(source) ? 'Not specified' : source;
            if (!sourcesByName.containsKey(key)) {
                sourcesByName.put(key, new Map<String, Object>{
                    'name' => key, 'won' => 0, 'amount' => ZERO, 'amountValue' => ZERO
                });
            }
            Map<String, Object> sourceRow = sourcesByName.get(key);
            String stage = (String)result.get('StageName');
            if (stage == 'Closed Won') {
                sourceRow.put('won', (Integer)sourceRow.get('won') + (Integer)result.get('rowCount'));
            }
            if (QUOTED_STAGES.contains(stage)) {
                sourceRow.put(
                    'amountValue',
                    (Decimal)sourceRow.get('amountValue') + decimalOrZero(result.get('totalAmount'))
                );
            }
        }
        List<Map<String, Object>> sourceRows = sourcesByName.values();

        Map<String, Object> activeSummary = aggregateSummary(
            'IsClosed = false AND Estimate_Sent_Date__c != null ' +
            'AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != \'Completed\')'
        );
        Map<String, Object> overdueSummary = aggregateSummary(
            'IsClosed = false AND Estimate_Sent_Date__c != null ' +
            'AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != \'Completed\') ' +
            'AND Next_Follow_Up_Date__c < :today'
        );
        Map<String, Object> dueTodaySummary = aggregateSummary(
            'IsClosed = false AND Estimate_Sent_Date__c != null ' +
            'AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != \'Completed\') ' +
            'AND Next_Follow_Up_Date__c = :today'
        );
        Map<String, Object> scheduledSummary = aggregateSummary(
            'IsClosed = false AND Estimate_Sent_Date__c != null ' +
            'AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != \'Completed\') ' +
            'AND Next_Follow_Up_Date__c > :today'
        );
        Map<String, Object> missingSummary = aggregateSummary(
            'IsClosed = false AND Estimate_Sent_Date__c != null ' +
            'AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != \'Completed\') ' +
            'AND Next_Follow_Up_Date__c = null'
        );

        List<Opportunity> attention = [
            SELECT Id, Name, Account.Name, Amount, Demo_Salesperson__c,
                   Next_Follow_Up_Date__c
            FROM Opportunity
            WHERE Estimate_Sent_Date__c != null
              AND IsClosed = false
              AND (Follow_Up_Status__c = null OR Follow_Up_Status__c != 'Completed')
              AND Next_Follow_Up_Date__c < :today
            WITH USER_MODE
            ORDER BY Next_Follow_Up_Date__c ASC, Amount DESC, Id
            LIMIT 5
        ];
        List<Map<String, Object>> attentionRows = new List<Map<String, Object>>();
        for (Opportunity opportunity : attention) {
            attentionRows.add(new Map<String, Object>{
                'Id' => opportunity.Id,
                'Name' => opportunity.Name,
                'Account' => new Map<String, Object>{ 'Name' => opportunity.Account.Name },
                'Amount' => opportunity.Amount,
                'Demo_Salesperson__c' => opportunity.Demo_Salesperson__c,
                'Next_Follow_Up_Date__c' => opportunity.Next_Follow_Up_Date__c
            });
        }

        return new Map<String, Object>{
            'totalRecordCount' => totalRecordCount,
            'openCount' => openCount,
            'quotedValue' => quotedPipeline,
            'awaitingCount' => (Integer)activeSummary.get('count'),
            'overdueCount' => (Integer)overdueSummary.get('count'),
            'overdueValue' => (Decimal)overdueSummary.get('amount'),
            'dueTodayCount' => (Integer)dueTodaySummary.get('count'),
            'scheduledCount' => (Integer)scheduledSummary.get('count'),
            'missingFollowUpCount' => (Integer)missingSummary.get('count'),
            'missingFollowUpValue' => (Decimal)missingSummary.get('amount'),
            'activeEstimateCount' => (Integer)activeSummary.get('count'),
            'activeEstimateValue' => (Decimal)activeSummary.get('amount'),
            'wonCount' => wonCount,
            'lostCount' => lostCount,
            'wonValue' => wonRevenue,
            'conversionRate' => wonCount + lostCount == 0 ? 0 :
                Integer.valueOf(String.valueOf(Math.round(((Decimal)wonCount / (wonCount + lostCount)) * 100))),
            'stageRows' => stageRows,
            'salespeople' => repRows,
            'sourceRows' => sourceRows,
            'attentionRows' => attentionRows
        };
    }

    @AuraEnabled
    public static Id recordCustomerContact(
        Id opportunityId, Date contactDate, String outcome, String notes, String requestKey
    ) {
        if (opportunityId == null || contactDate == null || contactDate > Date.today()
            || !CONTACT_OUTCOMES.contains(outcome) || String.isBlank(requestKey)) {
            throw new AuraHandledException('Choose a valid contact date and outcome before saving.');
        }
        Opportunity opportunity = getActionOpportunity(opportunityId);
        Contact contact = getPrimaryContact(opportunityId);
        Task activity = new Task(
            WhatId = opportunity.Id,
            WhoId = contact == null ? null : contact.Id,
            OwnerId = opportunity.OwnerId,
            Subject = 'Call',
            ActivityDate = contactDate,
            Status = 'Completed',
            Priority = 'Normal',
            Revenue_Operations_Action__c = 'Customer Contact',
            Description = String.isBlank(notes) ? 'Outcome: ' + outcome
                : 'Outcome: ' + outcome + '\n' + notes,
            Revenue_Operations_Request_Key__c = requestKey
        );
        Id activityId = insertTaskOnce(activity);
        Database.update(
            new Opportunity(Id = opportunity.Id, Last_Customer_Contact__c = contactDate),
            AccessLevel.USER_MODE
        );
        return activityId;
    }

    @AuraEnabled
    public static Id scheduleFollowUp(Id opportunityId, Date nextDate, String requestKey) {
        if (opportunityId == null || nextDate == null || String.isBlank(requestKey)) {
            throw new AuraHandledException('Choose an opportunity and a next follow-up date.');
        }
        Opportunity opportunity = getActionOpportunity(opportunityId);
        if (opportunity.IsClosed) {
            throw new AuraHandledException('Closed opportunities cannot be added to the active follow-up queue.');
        }

        String subject = 'Follow up on HVAC estimate';
        List<Task> existingTasks = [
            SELECT Id, Revenue_Operations_Action__c
            FROM Task
            WHERE WhatId = :opportunity.Id
              AND Subject = :subject
              AND ActivityDate = :nextDate
              AND (Revenue_Operations_Action__c = 'Follow-Up' OR Revenue_Operations_Action__c = null)
              AND Status != 'Completed'
            WITH USER_MODE
            LIMIT 1
        ];
        Id taskId;
        if (!existingTasks.isEmpty()) {
            taskId = existingTasks[0].Id;
            if (existingTasks[0].Revenue_Operations_Action__c == null) {
                Database.update(
                    new Task(Id = taskId, Revenue_Operations_Action__c = 'Follow-Up'),
                    AccessLevel.USER_MODE
                );
            }
        } else {
            Contact contact = getPrimaryContact(opportunityId);
            Task followUp = new Task(
                WhatId = opportunity.Id,
                WhoId = contact == null ? null : contact.Id,
                OwnerId = opportunity.OwnerId,
                Subject = subject,
                ActivityDate = nextDate,
                Status = 'Not Started',
                Priority = 'Normal',
                Revenue_Operations_Action__c = 'Follow-Up',
                Description = 'Scheduled follow-up for ' + opportunity.Name,
                Revenue_Operations_Request_Key__c = requestKey
            );
            taskId = insertTaskOnce(followUp);
        }

        Database.update(
            new Opportunity(
                Id = opportunity.Id,
                Next_Follow_Up_Date__c = nextDate,
                Follow_Up_Status__c = nextDate > Date.today() ? 'Scheduled'
                    : nextDate == Date.today() ? 'Due' : 'Overdue'
            ),
            AccessLevel.USER_MODE
        );
        return taskId;
    }

    @AuraEnabled
    public static void completeFollowUpTask(Id taskId) {
        if (taskId == null) {
            throw new AuraHandledException('Choose a follow-up Task to complete.');
        }
        List<Task> tasks = [
            SELECT Id, WhatId, ActivityDate, Status, Revenue_Operations_Action__c
            FROM Task
            WHERE Id = :taskId
            WITH USER_MODE
            LIMIT 1
        ];
        if (tasks.isEmpty() || tasks[0].WhatId == null || tasks[0].WhatId.getSObjectType() != Opportunity.SObjectType) {
            throw new AuraHandledException('The selected Task is not linked to an opportunity.');
        }
        Task taskRecord = tasks[0];
        if (taskRecord.Status == 'Completed') {
            return;
        }
        Opportunity opportunity = getActionOpportunity((Id)taskRecord.WhatId);
        Boolean isRevenueOperationsFollowUp = taskRecord.Revenue_Operations_Action__c == 'Follow-Up';
        taskRecord.Status = 'Completed';
        Database.update(taskRecord, AccessLevel.USER_MODE);

        if (isRevenueOperationsFollowUp && !opportunity.IsClosed && taskRecord.ActivityDate != null
            && taskRecord.ActivityDate == opportunity.Next_Follow_Up_Date__c) {
            Database.update(
                new Opportunity(
                    Id = opportunity.Id,
                    Follow_Up_Status__c = 'Completed',
                    Next_Follow_Up_Date__c = null
                ),
                AccessLevel.USER_MODE
            );
        }
    }

    @AuraEnabled
    public static void updateOpportunityDetails(
        Id opportunityId, String stageName, String objection, String lostReason
    ) {
        if (opportunityId == null || String.isBlank(stageName)) {
            throw new AuraHandledException('Choose an opportunity and a stage.');
        }
        Opportunity change = new Opportunity(
            Id = opportunityId,
            StageName = stageName,
            Customer_Objection__c = objection,
            Lost_Reason__c = String.isBlank(lostReason) ? null : lostReason
        );
        if (CLOSED_STAGES.contains(stageName)) {
            change.Next_Follow_Up_Date__c = null;
            change.Follow_Up_Status__c = 'Not Required';
        }
        Database.update(change, AccessLevel.USER_MODE);
    }

    @AuraEnabled
    public static Contact getPrimaryContact(Id opportunityId) {
        if (opportunityId == null) {
            return null;
        }
        Opportunity opportunity = [
            SELECT AccountId FROM Opportunity WHERE Id = :opportunityId WITH USER_MODE LIMIT 1
        ];
        List<Contact> contacts = [
            SELECT Id, Name, Email, Phone
            FROM Contact
            WHERE AccountId = :opportunity.AccountId
            WITH USER_MODE
            ORDER BY LastName
            LIMIT 1
        ];
        return contacts.isEmpty() ? null : contacts[0];
    }

    @AuraEnabled
    public static List<Task> getOpportunityTasks(Id opportunityId) {
        if (opportunityId == null) {
            throw new AuraHandledException('Choose an opportunity before loading its activity.');
        }
        return [
            SELECT Id, Subject, Status, ActivityDate, Description, Owner.Name, Who.Name,
                   Revenue_Operations_Action__c
            FROM Task
            WHERE WhatId = :opportunityId
            WITH USER_MODE
            ORDER BY LastModifiedDate DESC, Id
            LIMIT 100
        ];
    }

    private static Opportunity getActionOpportunity(Id opportunityId) {
        return [
            SELECT Id, Name, AccountId, OwnerId, IsClosed, Next_Follow_Up_Date__c
            FROM Opportunity
            WHERE Id = :opportunityId
            WITH USER_MODE
            LIMIT 1
        ];
    }

    private static Id insertTaskOnce(Task activity) {
        if (String.isBlank(activity.Revenue_Operations_Request_Key__c)
            || activity.Revenue_Operations_Request_Key__c.length() > 64) {
            throw new AuraHandledException('The activity request key is missing or invalid. Retry the action.');
        }
        try {
            Database.insert(activity, AccessLevel.USER_MODE);
            return activity.Id;
        } catch (DmlException error) {
            Boolean duplicateRequest = false;
            for (Integer i = 0; i < error.getNumDml(); i++) {
                if (error.getDmlStatusCode(i) == StatusCode.DUPLICATE_VALUE) {
                    duplicateRequest = true;
                }
            }
            if (!duplicateRequest) {
                throw error;
            }
        }
        List<Task> existing = [
            SELECT Id, WhatId, Subject, ActivityDate, Revenue_Operations_Action__c
            FROM Task
            WHERE Revenue_Operations_Request_Key__c = :activity.Revenue_Operations_Request_Key__c
            WITH USER_MODE
            LIMIT 1
        ];
        if (existing.isEmpty()) {
            throw new AuraHandledException(
                'This activity request was already submitted. Refresh the record before retrying.'
            );
        }
        Task existingActivity = existing[0];
        if (existingActivity.WhatId != activity.WhatId
            || existingActivity.Subject != activity.Subject
            || existingActivity.ActivityDate != activity.ActivityDate
            || existingActivity.Revenue_Operations_Action__c != activity.Revenue_Operations_Action__c) {
            throw new AuraHandledException(
                'This activity request key was already used for a different action. Refresh before retrying.'
            );
        }
        return existingActivity.Id;
    }

    private static List<Map<String, Object>> aggregateByRep(String filterCriteria) {
        String queryText =
            'SELECT Demo_Salesperson__c, COUNT(Id) rowCount, SUM(Amount) totalAmount ' +
            'FROM Opportunity WHERE ' + filterCriteria +
            ' GROUP BY Demo_Salesperson__c';
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        List<SObject> results = Database.queryWithBinds(
            queryText,
            new Map<String, Object>{ 'today' => Date.today() },
            AccessLevel.USER_MODE
        );
        for (SObject row : results) {
            AggregateResult result = (AggregateResult)row;
            rows.add(new Map<String, Object>{
                'name' => repKey(result.get('Demo_Salesperson__c')),
                'count' => (Integer)result.get('rowCount'),
                'amount' => decimalOrZero(result.get('totalAmount'))
            });
        }
        return rows;
    }

    private static Map<String, Object> aggregateSummary(String filterCriteria) {
        String queryText =
            'SELECT COUNT(Id) rowCount, SUM(Amount) totalAmount FROM Opportunity WHERE ' +
            filterCriteria;
        List<SObject> results = Database.queryWithBinds(
            queryText,
            new Map<String, Object>{ 'today' => Date.today() },
            AccessLevel.USER_MODE
        );
        AggregateResult result = (AggregateResult)results[0];
        return new Map<String, Object>{
            'count' => (Integer)result.get('rowCount'),
            'amount' => decimalOrZero(result.get('totalAmount'))
        };
    }

    private static String repKey(Object value) {
        String name = (String)value;
        return String.isBlank(name) ? 'unassigned:' : 'assigned:' + name;
    }

    private static Decimal decimalOrZero(Object value) {
        return value == null ? 0 : (Decimal)value;
    }

}
