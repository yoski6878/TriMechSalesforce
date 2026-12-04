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

    // --- Edits and deletes: only High Offender / New Hire / GP $50K+ approvals revert ---

    /** Approved proposal with one existing line, approved for the given reason. */
    private static Quote approvedWithLine(String reason) {
        Quote q = makeQuote('Draft', 'Not Started');
        insert line(q.Id);
        update new Quote(Id = q.Id, Status = 'In Review', Approval_Status__c = 'In Process', Approval_Reason__c = reason);
        update new Quote(Id = q.Id, Status = 'Approved', Approval_Status__c = 'Approved', Approved_Date__c = Datetime.now());
        return q;
    }

    private static QuoteLineItem lineOf(Id quoteId) {
        return [SELECT Id, Quantity, UnitPrice, Discount FROM QuoteLineItem WHERE QuoteId = :quoteId LIMIT 1];
    }

    @isTest
    static void editingQuantityOnHighRiskProposalRevertsToDraft() {
        setupCatalog();
        Quote q = approvedWithLine('New hire (within 6 months); Discount over threshold');

        Test.startTest();
        update new QuoteLineItem(Id = lineOf(q.Id).Id, Quantity = 5);
        Test.stopTest();

        Quote after = [SELECT Status, Approval_Status__c, Approved_Date__c FROM Quote WHERE Id = :q.Id];
        Assert.areEqual('Draft', after.Status, 'New hire approval: any line edit needs reapproval');
        Assert.areEqual('Not Started', after.Approval_Status__c);
        Assert.isNull(after.Approved_Date__c);
    }

    @isTest
    static void editingSalesPriceOnHighOffenderProposalRevertsToDraft() {
        setupCatalog();
        Quote q = approvedWithLine('High-offender rep');

        Test.startTest();
        update new QuoteLineItem(Id = lineOf(q.Id).Id, UnitPrice = 150.00);
        Test.stopTest();

        Assert.areEqual('Draft', [SELECT Status FROM Quote WHERE Id = :q.Id].Status);
    }

    @isTest
    static void editingDiscountOnHighGpProposalRevertsToDraft() {
        setupCatalog();
        Quote q = approvedWithLine('Gross profit at or over threshold');

        Test.startTest();
        update new QuoteLineItem(Id = lineOf(q.Id).Id, Discount = 5);
        Test.stopTest();

        Assert.areEqual('Draft', [SELECT Status FROM Quote WHERE Id = :q.Id].Status);
    }

    @isTest
    static void deletingLineOnHighRiskProposalRevertsToDraft() {
        setupCatalog();
        Quote q = approvedWithLine('High-offender rep');
        insert line(q.Id); // reverts (add rule); approve again so the delete is what we test
        update new Quote(Id = q.Id, Status = 'In Review', Approval_Status__c = 'In Process');
        update new Quote(Id = q.Id, Status = 'Approved', Approval_Status__c = 'Approved', Approved_Date__c = Datetime.now());

        Test.startTest();
        delete lineOf(q.Id);
        Test.stopTest();

        Assert.areEqual('Draft', [SELECT Status FROM Quote WHERE Id = :q.Id].Status);
    }

    @isTest
    static void editingOrDeletingOnOtherApprovalsStaysApproved() {
        setupCatalog();
        Quote discountOnly = approvedWithLine('Discount over threshold; Renewal item');
        Quote autoApproved = approvedWithLine('No approval criteria met - auto-approved');

        Test.startTest();
        update new QuoteLineItem(Id = lineOf(discountOnly.Id).Id, Quantity = 3, UnitPrice = 120.00);
        delete lineOf(autoApproved.Id);
        Test.stopTest();

        Assert.areEqual('Approved', [SELECT Status FROM Quote WHERE Id = :discountOnly.Id].Status,
            'Non high-risk approvals only revert when a line is added');
        Assert.areEqual('Approved', [SELECT Status FROM Quote WHERE Id = :autoApproved.Id].Status);
    }

    @isTest
    static void editingUnwatchedFieldDoesNotRevert() {
        setupCatalog();
        Quote q = approvedWithLine('High-offender rep');

        Test.startTest();
        update new QuoteLineItem(Id = lineOf(q.Id).Id, Description = 'Note only');
        Test.stopTest();

        Assert.areEqual('Approved', [SELECT Status FROM Quote WHERE Id = :q.Id].Status,
            'Only Quantity, Sales Price and Discount changes count');
    }

    // --- Edit pushes GP to $50K or more: reverts even when approved for another reason ---

    @isTest
    static void editPushingGpOverThresholdRevertsToDraft() {
        setupCatalog();
        Quote q = approvedWithLine('No approval criteria met - auto-approved');

        Test.startTest();
        update new QuoteLineItem(Id = lineOf(q.Id).Id, Quantity = 300); // 300 x $200 = $60K
        Test.stopTest();

        Assert.areEqual('Draft', [SELECT Status FROM Quote WHERE Id = :q.Id].Status,
            'GP now at or over $50K meets an approval condition');
    }

    @isTest
    static void editStayingUnderGpThresholdStaysApproved() {
        setupCatalog();
        Quote q = approvedWithLine('Discount over threshold');

        Test.startTest();
        update new QuoteLineItem(Id = lineOf(q.Id).Id, Quantity = 200); // $40K
        Test.stopTest();

        Assert.areEqual('Approved', [SELECT Status FROM Quote WHERE Id = :q.Id].Status);
    }

    @isTest
    static void exemptOwnerOverGpThresholdStaysApproved() {
        setupCatalog();
        update new Opportunity(Id = opportunityId, Exempt_From_Proposal_Approval__c = true);
        Quote q = approvedWithLine('Exempt owner - approval not required');

        Test.startTest();
        update new QuoteLineItem(Id = lineOf(q.Id).Id, Quantity = 300);
        Test.stopTest();

        Assert.areEqual('Approved', [SELECT Status FROM Quote WHERE Id = :q.Id].Status,
            'Exempt owners auto-approve on resubmit, so no revert');
    }

    @isTest
    static void highRiskReasonMatching() {
        Assert.isTrue(ProposalRevertToDraftOnLineAdd.isHighRisk('Discount over threshold; Gross profit at or over threshold'));
        Assert.isFalse(ProposalRevertToDraftOnLineAdd.isHighRisk('License change - upgrade'));
        Assert.isFalse(ProposalRevertToDraftOnLineAdd.isHighRisk(null));
    }
}
