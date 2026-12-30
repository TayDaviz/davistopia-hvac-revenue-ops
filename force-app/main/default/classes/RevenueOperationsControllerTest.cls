@IsTest
private class RevenueOperationsControllerTest {
    @TestSetup
    static void setupRecords() {
        Account accountRecord = new Account(Name = 'Fictional Test Home', Phone = '555-0101');
        insert accountRecord;
        insert new Contact(
            AccountId = accountRecord.Id,
            FirstName = 'Demo',
            LastName = 'Contact',
            Email = 'test-contact@example.invalid'
        );
        insert new Opportunity(
            Name = 'Test heat pump estimate',
            AccountId = accountRecord.Id,
            StageName = 'Estimate Sent',
            CloseDate = Date.today().addDays(20),
            Amount = 12500,
            Follow_Up_Status__c = 'Scheduled',
            Next_Follow_Up_Date__c = Date.today().addDays(3)
        );
    }

    @IsTest
    static void schedulesFollowUpAndCreatesTask() {
        Opportunity record = [SELECT Id FROM Opportunity LIMIT 1];
        Test.startTest();
        RevenueOperationsController.updateFollowUp(record.Id, Date.today(), false);
        Id taskId = RevenueOperationsController.createFollowUpTask(
            record.Id, 'Call about estimate', Date.today(), 'Review financing options.'
        );
        Test.stopTest();
        Opportunity updated = [
            SELECT Follow_Up_Status__c, Next_Follow_Up_Date__c FROM Opportunity WHERE Id = :record.Id
        ];
        System.assertEquals('Due', updated.Follow_Up_Status__c);
        System.assertEquals(Date.today(), updated.Next_Follow_Up_Date__c);
        System.assertEquals(1, [SELECT count() FROM Task WHERE Id = :taskId]);
    }

    @IsTest
    static void completingFollowUpClearsQueueDate() {
        Opportunity record = [SELECT Id FROM Opportunity LIMIT 1];
        RevenueOperationsController.updateFollowUp(record.Id, null, true);
        Opportunity updated = [
            SELECT Follow_Up_Status__c, Next_Follow_Up_Date__c, Last_Customer_Contact__c
            FROM Opportunity WHERE Id = :record.Id
        ];
        System.assertEquals('Completed', updated.Follow_Up_Status__c);
        System.assertEquals(null, updated.Next_Follow_Up_Date__c);
        System.assertEquals(Date.today(), updated.Last_Customer_Contact__c);
    }

    @IsTest
    static void closingOpportunityRemovesItFromFollowUpAndReturnsContact() {
        Opportunity record = [SELECT Id FROM Opportunity LIMIT 1];
        Contact primary = RevenueOperationsController.getPrimaryContact(record.Id);
        System.assertEquals('Demo Contact', primary.Name);
        RevenueOperationsController.updateOpportunityDetails(record.Id, 'Closed Lost', 'Timing was deferred.', 'Customer Deferred');
        Opportunity updated = [
            SELECT StageName, Follow_Up_Status__c, Next_Follow_Up_Date__c, Lost_Reason__c
            FROM Opportunity WHERE Id = :record.Id
        ];
        System.assertEquals('Closed Lost', updated.StageName);
        System.assertEquals('Not Required', updated.Follow_Up_Status__c);
        System.assertEquals(null, updated.Next_Follow_Up_Date__c);
        System.assertEquals('Customer Deferred', updated.Lost_Reason__c);
    }
}
