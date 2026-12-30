public with sharing class RevenueOperationsController {
    private static final Set<String> CLOSED_STAGES = new Set<String>{ 'Closed Won', 'Closed Lost' };

    @AuraEnabled(cacheable=true)
    public static List<Opportunity> getOpportunities() {
        return [
            SELECT Id, Name, AccountId, Account.Name, Amount, StageName, CloseDate,
                   Owner.Name, LeadSource, Next_Follow_Up_Date__c, Follow_Up_Status__c,
                   Estimate_Type__c, Lost_Reason__c, Last_Customer_Contact__c,
                   Estimate_Sent_Date__c, Customer_Objection__c, Demo_Salesperson__c,
                   Account.Phone, Account.BillingStreet, Account.BillingCity,
                   Account.BillingState, Account.BillingPostalCode
            FROM Opportunity
            WITH USER_MODE
            ORDER BY Next_Follow_Up_Date__c ASC NULLS LAST, CloseDate DESC
            LIMIT 500
        ];
    }

    @AuraEnabled
    public static void updateFollowUp(Id opportunityId, Date nextDate, Boolean completed) {
        if (opportunityId == null) {
            throw new AuraHandledException('Choose an opportunity before updating follow-up.');
        }
        Opportunity current = [
            SELECT Id, StageName FROM Opportunity WHERE Id = :opportunityId LIMIT 1
        ];
        if (CLOSED_STAGES.contains(current.StageName)) {
            throw new AuraHandledException('Closed opportunities cannot be added to the active follow-up queue.');
        }

        Opportunity change = new Opportunity(Id = opportunityId);
        if (completed == true) {
            change.Follow_Up_Status__c = 'Completed';
            change.Last_Customer_Contact__c = Date.today();
            change.Next_Follow_Up_Date__c = null;
        } else {
            if (nextDate == null) {
                throw new AuraHandledException('Select a next follow-up date.');
            }
            change.Next_Follow_Up_Date__c = nextDate;
            change.Follow_Up_Status__c = nextDate > Date.today() ? 'Scheduled'
                : nextDate == Date.today() ? 'Due' : 'Overdue';
        }
        Database.update(change, AccessLevel.USER_MODE);
    }

    @AuraEnabled
    public static Id createFollowUpTask(Id opportunityId, String subject, Date dueDate, String comments) {
        if (opportunityId == null || String.isBlank(subject) || dueDate == null) {
            throw new AuraHandledException('Opportunity, subject, and due date are required.');
        }
        Opportunity opportunity = [
            SELECT Id, Name, OwnerId, StageName FROM Opportunity WHERE Id = :opportunityId LIMIT 1
        ];
        if (CLOSED_STAGES.contains(opportunity.StageName)) {
            throw new AuraHandledException('Follow-up tasks are only available for open opportunities.');
        }
        Task taskRecord = new Task(
            WhatId = opportunity.Id,
            OwnerId = opportunity.OwnerId,
            Subject = subject,
            ActivityDate = dueDate,
            Status = 'Not Started',
            Priority = 'Normal',
            Description = comments
        );
        Database.insert(taskRecord, AccessLevel.USER_MODE);
        return taskRecord.Id;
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

    @AuraEnabled(cacheable=true)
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
}
