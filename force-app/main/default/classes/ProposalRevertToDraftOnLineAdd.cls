/**
 * Project 790: when a product line is added to an Approved proposal (Quote), send the
 * proposal back to Draft so it has to be resubmitted for approval.
 *
 * Resetting Approval_Status__c also resets Opportunity.Primary_Proposal_Status__c through
 * Quote_Update_Opportunity_Primary_Proposal_Status, so Send to Order Management stays
 * blocked until the proposal is approved again.
 *
 * Scope (agreed 2026-12-02): line inserts only. Edits and deletes of existing lines, and
 * proposals that are Accepted or In Review, are not handled yet.
 *
 * Called from QuoteLineItem_Trigger after insert, outside its run-once guard, so every
 * 200-record chunk is checked. Safe to run more than once: a proposal already in Draft
 * is skipped.
 */
public without sharing class ProposalRevertToDraftOnLineAdd {

    public static final String APPROVED = 'Approved';
    public static final String DRAFT = 'Draft';
    public static final String NOT_STARTED = 'Not Started';

    public static void afterInsert(List<QuoteLineItem> newLines) {
        Set<Id> quoteIds = new Set<Id>();
        for (QuoteLineItem line : newLines) {
            if (line.QuoteId != null) {
                quoteIds.add(line.QuoteId);
            }
        }
        if (quoteIds.isEmpty()) {
            return;
        }

        List<Quote> toRevert = new List<Quote>();
        for (Quote q : [SELECT Id FROM Quote WHERE Id IN :quoteIds AND Status = :APPROVED]) {
            toRevert.add(new Quote(
                Id = q.Id,
                Status = DRAFT,
                Approval_Status__c = NOT_STARTED,
                Approved_Date__c = null,
                Is_Submitted__c = false,
                Escalated__c = false,
                Escalated_Date__c = null
            ));
        }
        if (!toRevert.isEmpty()) {
            update toRevert;
        }
    }
}
