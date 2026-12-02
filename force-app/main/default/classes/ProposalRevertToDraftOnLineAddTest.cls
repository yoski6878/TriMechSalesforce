@isTest
private class ProposalRevertToDraftOnLineAddTest {

    private static Id pricebookEntryId;
    private static Id productId;
    private static Id opportunityId;

    private static void setupCatalog() {
        Account a = new Account(Name = 'ZZ Revert Draft Test Account');
        insert a;
        Product2 prod = new Product2(Name = 'ZZ Revert Draft Product', IsActive = true, CurrencyIsoCode = 'USD');
        insert prod;
        productId = prod.Id;
        PricebookEntry pbe = new PricebookEntry(Pricebook2Id = Test.getStandardPricebookId(), CurrencyIsoCode = 'USD',
            Product2Id = prod.Id, IsActive = true, UnitPrice = 200.00);
        insert pbe;
        pricebookEntryId = pbe.Id;
        Opportunity o = new Opportunity(Name = 'ZZ Revert Draft Opp', CurrencyIsoCode = 'USD', CloseDate = Date.today(),
            Actual_Close_Date__c = Date.today(), StageName = 'Qualified', AccountId = a.Id);
        insert o;
        opportunityId = o.Id;
    }

    private static Quote makeQuote(String status, String approvalStatus) {
        Quote q = new Quote(Name = 'ZZ Revert Draft Quote ' + status, CurrencyIsoCode = 'USD',
            Pricebook2Id = Test.getStandardPricebookId(), OpportunityId = opportunityId);
        insert q;
        if (status == ProposalRevertToDraftOnLineAdd.DRAFT) {
            return q;
        }
        // Follow the real path: validation only allows Draft -> In Review.
        update new Quote(Id = q.Id, Status = 'In Review', Approval_Status__c = 'In Process');
        if (status == ProposalRevertToDraftOnLineAdd.APPROVED) {
            update new Quote(Id = q.Id, Status = status, Approval_Status__c = approvalStatus,
                Approved_Date__c = Datetime.now());
        }
        return q;
    }

    private static QuoteLineItem line(Id quoteId) {
        return new QuoteLineItem(QuoteId = quoteId, Product2Id = productId, PricebookEntryId = pricebookEntryId,
            UnitPrice = 200.00, Quantity = 1);
    }

    @isTest
    static void addingLineToApprovedProposalRevertsToDraft() {
        setupCatalog();
        Quote q = makeQuote('Approved', 'Approved');

        Test.startTest();
        insert line(q.Id);
        Test.stopTest();

        Quote after = [SELECT Status, Approval_Status__c, Approved_Date__c, Is_Submitted__c, Escalated__c FROM Quote WHERE Id = :q.Id];
        Assert.areEqual('Draft', after.Status, 'Approved proposal goes back to Draft when a line is added');
        Assert.areEqual('Not Started', after.Approval_Status__c, 'Approval status resets so it must be resubmitted');
        Assert.isNull(after.Approved_Date__c, 'Approved date is cleared');
        Assert.isFalse(after.Is_Submitted__c);
        Assert.isFalse(after.Escalated__c);
    }

    @isTest
    static void addingSeveralLinesAtOnceRevertsOnce() {
        setupCatalog();
        Quote q = makeQuote('Approved', 'Approved');

        Test.startTest();
        insert new List<QuoteLineItem>{ line(q.Id), line(q.Id), line(q.Id) };
        Test.stopTest();

        Assert.areEqual('Draft', [SELECT Status FROM Quote WHERE Id = :q.Id].Status);
    }

    @isTest
    static void draftAndInReviewProposalsAreUntouched() {
        setupCatalog();
        Quote draft = makeQuote('Draft', 'Not Started');
        Quote inReview = makeQuote('In Review', 'In Process');

        Test.startTest();
        insert new List<QuoteLineItem>{ line(draft.Id), line(inReview.Id) };
        Test.stopTest();

        Quote d = [SELECT Status, Approval_Status__c FROM Quote WHERE Id = :draft.Id];
        Quote r = [SELECT Status, Approval_Status__c FROM Quote WHERE Id = :inReview.Id];
        Assert.areEqual('Draft', d.Status);
        Assert.areEqual('In Review', r.Status, 'In Review is out of scope for now');
        Assert.areEqual('In Process', r.Approval_Status__c);
    }
}
