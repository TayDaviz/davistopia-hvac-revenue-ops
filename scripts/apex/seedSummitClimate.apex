// Fictional-only, rerunnable seed set. Existing matching names are updated in place.
List<String> customerNames = new List<String>{
    'Alder Creek Residence', 'Bluebird Family Home', 'Canyon Ridge Property', 'Cedar Grove House',
    'Copperline Retail Center', 'Driftwood Bungalow', 'Evergreen Dental Studio', 'Fairview Townhomes',
    'Fox Hollow Residence', 'Granite Peak Offices', 'Harborview Cottage', 'Juniper Lane Home',
    'Lakeside Market', 'Maple Street Residence', 'Northstar Fitness Club', 'Oak Terrace Home',
    'Pinecrest Duplex', 'Redtail Workshop', 'Silverleaf Residence', 'Willow Bend Offices'
};
List<String> sources = new List<String>{'Web','Employee Referral','Trade Show','Partner','Word of mouth','Advertisement','Other'};
List<String> cities = new List<String>{'Summit', 'Pine Valley', 'Cedar Ridge', 'Lakeview'};
List<String> firstNames = new List<String>{'Morgan','Riley','Casey','Jordan','Taylor'};
Map<String, Account> accountsByName = new Map<String, Account>();
for (Account a : [SELECT Id, Name FROM Account WHERE Name IN :customerNames]) accountsByName.put(a.Name, a);
List<Account> accountWrites = new List<Account>();
for (Integer i = 0; i < customerNames.size(); i++) {
    String name = customerNames[i];
    Account a = accountsByName.containsKey(name) ? accountsByName.get(name) : new Account(Name = name);
    a.Phone = '555-01' + String.valueOf(10 + i);
    a.BillingStreet = String.valueOf(100 + (i * 7)) + ' Demo Avenue';
    a.BillingCity = cities[Math.mod(i, 4)];
    a.BillingState = 'CO';
    a.BillingPostalCode = '80' + String.valueOf(100 + i);
    accountWrites.add(a);
}
upsert accountWrites;
for (Account a : accountWrites) accountsByName.put(a.Name, a);
Set<Id> accountIds = new Map<Id, Account>(accountWrites).keySet();
Set<Id> accountsWithContacts = new Set<Id>();
for (Contact c : [SELECT AccountId FROM Contact WHERE AccountId IN :accountIds]) accountsWithContacts.add(c.AccountId);
List<Contact> contacts = new List<Contact>();
for (Integer i = 0; i < accountWrites.size(); i++) {
    Account a = accountWrites[i];
    if (!accountsWithContacts.contains(a.Id)) contacts.add(new Contact(
        AccountId = a.Id, FirstName = firstNames[Math.mod(i, 5)],
        LastName = 'Demo ' + String.valueOf(i + 1), Email = 'demo' + String.valueOf(i + 1) + '@example.invalid',
        Phone = a.Phone
    ));
}
if (!contacts.isEmpty()) insert contacts;

List<String> leadEmails = new List<String>{
    'new-lead-one@example.invalid', 'new-lead-two@example.invalid',
    'new-lead-three@example.invalid', 'new-lead-four@example.invalid'
};
Map<String, Lead> existingLeads = new Map<String, Lead>();
for (Lead l : [SELECT Id, Email FROM Lead WHERE Email IN :leadEmails]) existingLeads.put(l.Email, l);
String defaultLeadStatus = [
    SELECT MasterLabel FROM LeadStatus WHERE IsConverted = false AND IsDefault = true LIMIT 1
].MasterLabel;
List<Lead> demoLeads = new List<Lead>();
for (Integer i = 0; i < leadEmails.size(); i++) {
    Lead l = existingLeads.containsKey(leadEmails[i]) ? existingLeads.get(leadEmails[i]) : new Lead();
    l.FirstName = firstNames[i];
    l.LastName = 'HVAC Prospect ' + String.valueOf(i + 1);
    l.Company = 'Summit Climate Demo Household ' + String.valueOf(i + 1);
    l.Email = leadEmails[i];
    l.Phone = '555-019' + String.valueOf(i);
    l.Status = defaultLeadStatus;
    l.LeadSource = sources[i];
    demoLeads.add(l);
}
upsert demoLeads;

List<String> opportunityNames = new List<String>{
    'Alder Creek complete AC replacement', 'Bluebird heat pump installation', 'Canyon Ridge compressor repair',
    'Cedar Grove preventive maintenance', 'Copperline commercial HVAC install', 'Driftwood ductwork replacement',
    'Evergreen rooftop unit proposal', 'Fairview heat pump installation', 'Fox Hollow AC replacement',
    'Granite Peak maintenance agreement', 'Harborview compressor repair', 'Juniper Lane system replacement',
    'Lakeside kitchen exhaust upgrade', 'Maple Street heat pump proposal', 'Northstar HVAC installation',
    'Oak Terrace AC replacement', 'Pinecrest ductwork improvement', 'Redtail shop heater install',
    'Silverleaf maintenance visit', 'Willow Bend commercial replacement', 'Alder Creek thermostat upgrade',
    'Bluebird furnace replacement', 'Canyon Ridge annual service', 'Cedar Grove mini-split install',
    'Evergreen air handler replacement', 'Fairview repair estimate', 'Granite Peak controls upgrade',
    'Harborview comfort system'
};
List<String> stageValues = new List<String>{
    'Follow-Up','Contacted','Appointment Scheduled','Estimate Sent','Follow-Up','Closed Won','Closed Lost',
    'Estimate Sent','Follow-Up','Closed Won','Closed Lost','Follow-Up','Appointment Scheduled','Closed Won',
    'Estimate Sent','Closed Lost','Contacted','Closed Won','Estimate Sent','Follow-Up','New Lead',
    'Closed Won','Closed Lost','Appointment Scheduled','Closed Won','Estimate Sent','Closed Lost','Follow-Up'
};
List<String> reps = new List<String>{'Alex Morgan','Jamie Chen','Riley Brooks'};
List<String> types = new List<String>{
    'System Replacement','New Installation','Repair','Maintenance','New Installation','Other','New Installation',
    'New Installation','System Replacement','Maintenance','Repair','System Replacement','Other','New Installation',
    'New Installation','System Replacement','Other','New Installation','Maintenance','System Replacement',
    'Other','System Replacement','Maintenance','New Installation','System Replacement','Repair','Other','System Replacement'
};
List<Decimal> amounts = new List<Decimal>{12500,17600,1850,640,42800,7200,21900,16500,13200,4800,2400,15400,11800,19300,38000,12700,5300,8900,760,51600,950,13800,920,11200,14900,2100,8400,16800};
List<Integer> nextOffset = new List<Integer>{-6,0,0,-12,4,-2,7,0,-9,12,-5,-16,3,0,-1,18,6,-3,10,-8,2,-11,0,5,-4,1,-7,14};
List<String> lostReasons = new List<String>{null,null,null,null,null,null,null,null,null,null,null,null,null,null,null,'Price',null,null,null,null,null,null,'No Response',null,null,null,'Competitor',null};
Map<String, Opportunity> existingByName = new Map<String, Opportunity>();
for (Opportunity o : [SELECT Id, Name FROM Opportunity WHERE Name IN :opportunityNames]) existingByName.put(o.Name, o);
List<Opportunity> opportunityWrites = new List<Opportunity>();
Date today = Date.today();
for (Integer i = 0; i < opportunityNames.size(); i++) {
    String stage = stageValues[i];
    Boolean isClosed = stage == 'Closed Won' || stage == 'Closed Lost';
    Integer sentOffset = i == 0 ? 5 : Math.mod(i, 17) + 2;
    Date sentDate = (stage == 'Estimate Sent' || stage == 'Follow-Up' || isClosed) ? today.addDays(-sentOffset) : null;
    Date followDate = isClosed ? null : today.addDays(nextOffset[i]);
    String status = isClosed ? 'Not Required' : (followDate > today ? 'Scheduled' : followDate == today ? 'Due' : 'Overdue');
    Opportunity o = existingByName.containsKey(opportunityNames[i]) ? existingByName.get(opportunityNames[i]) : new Opportunity();
    o.Name = opportunityNames[i];
    o.AccountId = accountsByName.get(customerNames[Math.mod(i, customerNames.size())]).Id;
    o.StageName = stage;
    o.Amount = amounts[i];
    o.CloseDate = isClosed ? today.addDays(-Math.mod(i, 20) - 1) : today.addDays(30 + Math.mod(i, 40));
    o.LeadSource = sources[Math.mod(i, sources.size())];
    o.Demo_Salesperson__c = reps[Math.mod(i, reps.size())];
    o.Estimate_Type__c = types[i];
    o.Estimate_Sent_Date__c = sentDate;
    o.Last_Customer_Contact__c = sentDate == null ? today.addDays(-2) : sentDate.addDays(2);
    o.Next_Follow_Up_Date__c = followDate;
    o.Follow_Up_Status__c = status;
    o.Lost_Reason__c = lostReasons[i];
    o.Customer_Objection__c = i == 0 ? 'The customer likes the proposal but wants to compare financing options before making a decision.' :
        i == 7 ? 'Customer asked whether financing can include the electrical panel work.' :
        (stage == 'Closed Lost' ? 'Customer selected another option after reviewing project timing and total installed cost.' : 'Customer wants a clear explanation of equipment options, installed price, and warranty coverage.');
    opportunityWrites.add(o);
}
upsert opportunityWrites;
System.debug('Seeded ' + accountWrites.size() + ' fictional Summit Climate accounts, ' + demoLeads.size() + ' leads, and ' + opportunityWrites.size() + ' HVAC opportunities.');
