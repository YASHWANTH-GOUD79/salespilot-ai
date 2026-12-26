@IsTest
private class LeadDuplicateServiceTest {

    private static User createAdminWithPermSet() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        String key = 'dupadmin' + String.valueOf(Datetime.now().getTime()) + '@salespilot.test';
        User u = new User(
            FirstName = 'Dup', LastName = 'Admin', Email = key, Username = key,
            Alias = 'dupadmin', TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US', EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US', ProfileId = p.Id
        );
        insert u;
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'SalesPilot_Admin' LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }

    @IsTest
    static void testEmailAndCompanyPhoneDuplicates() {
        User admin = createAdminWithPermSet();
        System.runAs(admin) {
            Lead existing = new Lead(
                LastName = 'Existing', Company = 'Acme Corp',
                Email = 'Alice@Acme.com', Phone = '(555) 123-4567'
            );
            insert existing;

            Lead emailDup = new Lead(
                LastName = 'EmailDup', Company = 'Other Co',
                Email = '  alice@acme.com  '
            );
            Lead phoneDup = new Lead(
                LastName = 'PhoneDup', Company = 'acme corp',
                Phone = '555.123.4567'
            );
            Lead weakPhone = new Lead(
                LastName = 'WeakPhone', Company = 'acme corp',
                Phone = '1234'
            );
            Lead uniqueLead = new Lead(
                LastName = 'Unique', Company = 'Unique Inc',
                Email = 'bob@unique.com', Phone = '9998887777'
            );

            Test.startTest();
            List<LeadDuplicateService.DuplicateMatch> matches = LeadDuplicateService.flagDuplicates(
                new List<Lead>{ emailDup, phoneDup, weakPhone, uniqueLead }
            );
            Test.stopTest();

            System.assertEquals(true, emailDup.Duplicate_Flag__c, 'Case-insensitive email must flag duplicate');
            System.assertEquals(true, phoneDup.Duplicate_Flag__c, 'Normalized company + phone must flag duplicate');
            System.assertEquals(false, weakPhone.Duplicate_Flag__c, 'Short phone (<7 digits) must not trigger false match');
            System.assertEquals(false, uniqueLead.Duplicate_Flag__c, 'Unique lead must not be flagged');
            System.assertEquals(2, matches.size(), 'Exactly 2 duplicates should be reported');
            System.assertEquals('Exact Email Match', matches[0].matchReason);
            System.assertEquals('Company and Phone Match', matches[1].matchReason);
        }
    }

    @IsTest
    static void testInBatchDuplicatesAndNullGuards() {
        User admin = createAdminWithPermSet();
        System.runAs(admin) {
            Lead a = new Lead(LastName = 'A', Company = 'BatchCo', Email = 'dup@batch.com');
            Lead b = new Lead(LastName = 'B', Company = 'BatchCo', Email = 'DUP@batch.com');
            Lead c = new Lead(LastName = 'C', Company = 'NoContact');

            Test.startTest();
            List<LeadDuplicateService.DuplicateMatch> matches = LeadDuplicateService.flagDuplicates(new List<Lead>{ a, b, c });
            System.assertEquals(0, LeadDuplicateService.flagDuplicates(null).size());
            System.assertEquals(0, LeadDuplicateService.checkAndSave(new Set<Id>()).size());
            Test.stopTest();

            System.assertEquals(false, a.Duplicate_Flag__c);
            System.assertEquals(true, b.Duplicate_Flag__c, 'Second lead in batch with same email must be flagged');
            System.assertEquals(false, c.Duplicate_Flag__c);
            System.assertEquals(1, matches.size());
        }
    }

    @IsTest
    static void testCheckAndSaveAndBulk200() {
        User admin = createAdminWithPermSet();
        System.runAs(admin) {
            Lead seed = new Lead(LastName = 'Seed', Company = 'SeedCo', Email = 'seed@bulk.com');
            insert seed;

            List<Lead> bulkLeads = new List<Lead>();
            for (Integer i = 0; i < 200; i++) {
                bulkLeads.add(new Lead(
                    LastName = 'Lead' + i,
                    Company = 'BulkCo ' + i,
                    Email = (i < 10) ? 'seed@bulk.com' : 'u' + i + '@bulk.com'
                ));
            }
            insert bulkLeads;

            Set<Id> ids = new Map<Id, Lead>(bulkLeads).keySet();

            Test.startTest();
            List<LeadDuplicateService.DuplicateMatch> matches = LeadDuplicateService.checkAndSave(ids);
            Test.stopTest();

            System.assertEquals(10, matches.size(), '10 leads matched seed email');
            Integer flagged = [SELECT COUNT() FROM Lead WHERE Id IN :ids AND Duplicate_Flag__c = true];
            System.assertEquals(10, flagged, '10 leads should have Duplicate_Flag__c = true');
        }
    }
}
