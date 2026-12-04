@isTest
private class ProposalApprovalEscalationJobTest {

    private static User makeUser(String alias, Id managerId) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        String unique = alias + String.valueOf(Crypto.getRandomInteger()).replace('-', '');
        User u = new User(
            Alias = alias,
            Email = unique + '@example.com',
            Username = unique + '@trimech.test',
            LastName = 'Escalation ' + alias,
            ProfileId = p.Id,
            ManagerId = managerId,
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert u;
        return u;
    }

    /** Creates a Quote owned by the rep and submits it to the Proposal Approval Process. */
    private static Quote submitProposal(User rep) {
        Quote q;
        System.runAs(rep) {
            Account a = new Account(Name = 'ZZ Escalation Test Account');
            insert a;
            Opportunity o = new Opportunity(
                Name = 'ZZ Escalation Test Opp',
                AccountId = a.Id,
                StageName = 'Prospecting',
                CloseDate = Date.today().addDays(30)
            );
            insert o;
            q = new Quote(Name = 'ZZ Escalation Test Proposal', OpportunityId = o.Id, Status = 'Draft');
            insert q;
            q.Status = 'In Review';
            update q;

            Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
            req.setObjectId(q.Id);
            req.setProcessDefinitionNameOrId(ProposalApprovalEscalationJob.APPROVAL_PROCESS_NAME);
            req.setSkipEntryCriteria(true);
            Approval.process(req);
        }
        return q;
    }

    private static Id pendingActorId(Id quoteId) {
        return [
            SELECT ActorId FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.TargetObjectId = :quoteId AND ProcessInstance.Status = 'Pending'
        ].ActorId;
    }

    @isTest
    static void escalatesToApproversManager() {
        User director = makeUser('escdir', null);
        User manager = makeUser('escmgr', director.Id);
        User rep = makeUser('escrep', manager.Id);
        Quote q = submitProposal(rep);
        Assert.areEqual(manager.Id, pendingActorId(q.Id), 'Approval starts with the rep\'s manager');

        ProposalApprovalEscalationJob.escalationHours = 0;
        Test.startTest();
        Integer escalated = ProposalApprovalEscalationJob.run();
        Test.stopTest();

        Assert.areEqual(1, escalated, 'One proposal should be escalated');
        Quote after = [SELECT Escalated__c, Escalated_Date__c FROM Quote WHERE Id = :q.Id];
        Assert.isTrue(after.Escalated__c, 'Quote should be marked escalated');
        Assert.isNotNull(after.Escalated_Date__c, 'Escalated date should be stamped');
        Assert.areEqual(director.Id, pendingActorId(q.Id), 'Work item should move to the approver\'s manager');

        // A second run must not escalate the same proposal again.
        Assert.areEqual(0, ProposalApprovalEscalationJob.run(), 'Already escalated proposals are skipped');
    }

    @isTest
    static void approverWithoutManagerKeepsItemButIsEscalated() {
        User manager = makeUser('escmgr', null);
        User rep = makeUser('escrep', manager.Id);
        Quote q = submitProposal(rep);

        ProposalApprovalEscalationJob.escalationHours = 0;
        Test.startTest();
        Integer escalated = ProposalApprovalEscalationJob.run();
        Test.stopTest();

        Assert.areEqual(1, escalated, 'Proposal is still marked escalated so the group is notified');
        Assert.isTrue([SELECT Escalated__c FROM Quote WHERE Id = :q.Id].Escalated__c);
        Assert.areEqual(manager.Id, pendingActorId(q.Id), 'With no manager to escalate to, the approver is unchanged');
    }

    @isTest
    static void skipsApprovalsYoungerThanThreshold() {
        User manager = makeUser('escmgr', null);
        User rep = makeUser('escrep', manager.Id);
        Quote q = submitProposal(rep);

        Test.startTest();
        Integer escalated = ProposalApprovalEscalationJob.run();
        Test.stopTest();

        Assert.areEqual(0, escalated, 'A just-submitted proposal is not escalated');
        Assert.isFalse([SELECT Escalated__c FROM Quote WHERE Id = :q.Id].Escalated__c);
    }

    @isTest
    static void schedulableEntryPointRuns() {
        Test.startTest();
        String jobId = System.schedule('ZZ Proposal Escalation Test', '0 0 * * * ?', new ProposalApprovalEscalationJob());
        Test.stopTest();
        Assert.isNotNull(jobId);
    }
}
