/**
 * Project 790, Requirement 7: 24-hour escalation for pending proposal approvals.
 *
 * Runs hourly as a scheduled job. Finds Proposal Approval Process work items that
 * have been pending for at least ESCALATION_HOURS on Quotes that are still
 * In Review and not yet escalated, reassigns each work item to the current
 * approver's manager (User.ManagerId), and stamps Escalated__c / Escalated_Date__c
 * on the Quote. The Quote_Submit_For_Approval flow then emails the
 * Proposal_Approval_Escalation_Mgrs public group.
 *
 * Escalation goes to a person, not a group: Salesforce lets only users and queues
 * act on an approval, and Quote cannot be a queue object. A work item assigned to
 * a public group shows Approve/Reject to no one but admins.
 *
 * When the approver has no active manager, or the manager owns the Quote (which
 * would make them approve their own proposal), the work item stays with the current
 * approver. The Quote is still marked escalated so the escalation group is emailed
 * and can reassign it by hand.
 *
 * Replaces the 24-hour scheduled path that used to live on Quote_Submit_For_Approval.
 * That path ran in the submitting rep's context, and reps cannot reassign approval
 * work items, so every rep-submitted escalation failed. Scheduled Apex runs as the
 * admin user who scheduled it.
 *
 * Schedule (hourly, run as an active System Administrator):
 *   System.schedule('Proposal Approval Escalation - Hourly', '0 0 * * * ?', new ProposalApprovalEscalationJob());
 */
public without sharing class ProposalApprovalEscalationJob implements Schedulable {

    public static final String APPROVAL_PROCESS_NAME = 'Proposal_Approval_Process';
    public static final Integer MAX_PER_RUN = 200;

    @TestVisible
    private static Integer escalationHours = 24;

    public void execute(SchedulableContext context) {
        run();
    }

    /** Escalates every eligible pending approval. Returns the number of Quotes escalated. */
    public static Integer run() {
        Datetime cutoff = Datetime.now().addHours(-escalationHours);

        List<ProcessInstanceWorkitem> workItems = [
            SELECT Id, ActorId, ProcessInstance.TargetObjectId
            FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.Status = 'Pending'
              AND ProcessInstance.ProcessDefinition.DeveloperName = :APPROVAL_PROCESS_NAME
              AND CreatedDate <= :cutoff
            ORDER BY CreatedDate
            LIMIT :MAX_PER_RUN
        ];
        if (workItems.isEmpty()) {
            return 0;
        }

        Set<Id> quoteIds = new Set<Id>();
        Set<Id> actorIds = new Set<Id>();
        for (ProcessInstanceWorkitem wi : workItems) {
            quoteIds.add(wi.ProcessInstance.TargetObjectId);
            actorIds.add(wi.ActorId);
        }
        Map<Id, Quote> eligibleQuotes = new Map<Id, Quote>([
            SELECT Id, OwnerId FROM Quote
            WHERE Id IN :quoteIds
              AND Status = 'In Review'
              AND Escalated__c = false
        ]);
        if (eligibleQuotes.isEmpty()) {
            return 0;
        }

        // Approver -> active manager. Actors that are not users (groups) have no manager.
        Map<Id, Id> managerByActorId = new Map<Id, Id>();
        for (User u : [
            SELECT Id, ManagerId FROM User
            WHERE Id IN :actorIds
              AND ManagerId != null
              AND Manager.IsActive = true
        ]) {
            managerByActorId.put(u.Id, u.ManagerId);
        }

        Datetime now = Datetime.now();
        Map<Id, Quote> quotesToUpdate = new Map<Id, Quote>();
        List<ProcessInstanceWorkitem> toReassign = new List<ProcessInstanceWorkitem>();
        Map<Id, Id> quoteIdByWorkItemId = new Map<Id, Id>();
        for (ProcessInstanceWorkitem wi : workItems) {
            Quote q = eligibleQuotes.get(wi.ProcessInstance.TargetObjectId);
            if (q == null || quotesToUpdate.containsKey(q.Id)) {
                continue;
            }
            Id managerId = managerByActorId.get(wi.ActorId);
            if (managerId != null && managerId != q.OwnerId) {
                toReassign.add(new ProcessInstanceWorkitem(Id = wi.Id, ActorId = managerId));
                quoteIdByWorkItemId.put(wi.Id, q.Id);
            } else {
                // Nobody to escalate to: leave the approver in place, still notify the group.
                quotesToUpdate.put(q.Id, new Quote(Id = q.Id, Escalated__c = true, Escalated_Date__c = now));
            }
        }

        // Mark a Quote escalated only when its work item was reassigned successfully.
        if (!toReassign.isEmpty()) {
            List<Database.SaveResult> reassignResults = Database.update(toReassign, false);
            for (Integer i = 0; i < reassignResults.size(); i++) {
                Id workItemId = toReassign[i].Id;
                if (reassignResults[i].isSuccess()) {
                    Id quoteId = quoteIdByWorkItemId.get(workItemId);
                    quotesToUpdate.put(quoteId, new Quote(Id = quoteId, Escalated__c = true, Escalated_Date__c = now));
                } else {
                    System.debug(LoggingLevel.ERROR, 'ProposalApprovalEscalationJob: could not reassign work item '
                        + workItemId + ': ' + reassignResults[i].getErrors());
                }
            }
        }

        Integer escalated = 0;
        List<Quote> quoteList = quotesToUpdate.values();
        List<Database.SaveResult> quoteResults = Database.update(quoteList, false);
        for (Integer i = 0; i < quoteResults.size(); i++) {
            if (quoteResults[i].isSuccess()) {
                escalated++;
            } else {
                System.debug(LoggingLevel.ERROR, 'ProposalApprovalEscalationJob: could not mark Quote '
                    + quoteList[i].Id + ' escalated: ' + quoteResults[i].getErrors());
            }
        }
        return escalated;
    }
}
