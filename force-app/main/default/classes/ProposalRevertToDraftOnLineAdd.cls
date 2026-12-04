/**
 * Project 790: send an Approved proposal (Quote) back to Draft when its product lines change,
 * so it has to be resubmitted for approval.
 *
 * Rules (agreed with the business owner 2026-12-03):
 *   - Adding a line reverts any Approved proposal.
 *   - Editing Quantity, Sales Price or Discount on a line, or deleting a line, reverts only
 *     proposals whose approval was triggered by a high-risk condition: High-offender rep,
 *     New hire (within 6 months), or Gross profit at or over the $50K threshold. These are
 *     read from Approval_Reason__c, which Quote_Evaluate_Approval_Rules writes on submit.
 *   - Editing or deleting a line on any other Approved proposal also reverts it when the change
 *     leaves Gross Profit at or over $50K (agreed 2026-12-04), because that now meets an
 *     approval condition. Skipped for exempt owners, whose resubmission auto-approves anyway.
 *     GP is summed from the lines (SUM(TotalPrice) - SUM(Product_Purchase_Price__c), the same
 *     math as Quote.Gross_Profit__c) because the Quote roll-ups are not recalculated yet when
 *     the line trigger runs.
 *
 * Resetting Approval_Status__c also resets Opportunity.Primary_Proposal_Status__c through
 * Quote_Update_Opportunity_Primary_Proposal_Status, so Send to Order Management stays
 * blocked until the proposal is approved again.
 *
 * Called from QuoteLineItem_Trigger outside its run-once guards, so every 200-record chunk is
 * checked. Safe to run more than once: a proposal already in Draft is skipped.
 */
public without sharing class ProposalRevertToDraftOnLineAdd {

    public static final String APPROVED = 'Approved';
    public static final String DRAFT = 'Draft';
    public static final String NOT_STARTED = 'Not Started';

    /** Approval_Reason__c fragments that make any line change require reapproval. */
    public static final List<String> HIGH_RISK_REASONS = new List<String>{
        'High-offender rep',
        'New hire (within 6 months)',
        'Gross profit at or over threshold'
    };

    public static void afterInsert(List<QuoteLineItem> newLines) {
        revert(quoteIdsOf(newLines), false);
    }

    public static void afterUpdate(List<QuoteLineItem> newLines, Map<Id, QuoteLineItem> oldMap) {
        List<QuoteLineItem> changed = new List<QuoteLineItem>();
        for (QuoteLineItem line : newLines) {
            QuoteLineItem old = oldMap.get(line.Id);
            if (old != null && (line.Quantity != old.Quantity
                    || line.UnitPrice != old.UnitPrice
                    || line.Discount != old.Discount)) {
                changed.add(line);
            }
        }
        revert(quoteIdsOf(changed), true);
    }

    public static void afterDelete(List<QuoteLineItem> oldLines) {
        revert(quoteIdsOf(oldLines), true);
    }

    private static Set<Id> quoteIdsOf(List<QuoteLineItem> lines) {
        Set<Id> quoteIds = new Set<Id>();
        for (QuoteLineItem line : lines) {
            if (line.QuoteId != null) {
                quoteIds.add(line.QuoteId);
            }
        }
        return quoteIds;
    }

    /** Same value as GPThreshold in Quote_Evaluate_Approval_Rules. */
    public static final Decimal GP_THRESHOLD = 50000;

    private static void revert(Set<Id> quoteIds, Boolean highRiskOnly) {
        if (quoteIds.isEmpty()) {
            return;
        }
        List<Quote> approved = [
            SELECT Id, Approval_Reason__c, Opportunity.Exempt_From_Proposal_Approval__c
            FROM Quote WHERE Id IN :quoteIds AND Status = :APPROVED
        ];
        if (approved.isEmpty()) {
            return;
        }
        Map<Id, Decimal> grossProfit = highRiskOnly ? grossProfitByQuote(quoteIds) : new Map<Id, Decimal>();

        List<Quote> toRevert = new List<Quote>();
        for (Quote q : approved) {
            if (highRiskOnly && !isHighRisk(q.Approval_Reason__c) && !nowOverGpThreshold(q, grossProfit)) {
                continue;
            }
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

    private static Boolean nowOverGpThreshold(Quote q, Map<Id, Decimal> grossProfit) {
        if (q.Opportunity != null && q.Opportunity.Exempt_From_Proposal_Approval__c == true) {
            return false;
        }
        Decimal gp = grossProfit.get(q.Id);
        return gp != null && gp >= GP_THRESHOLD;
    }

    private static Map<Id, Decimal> grossProfitByQuote(Set<Id> quoteIds) {
        // Summed in Apex, not with SOQL SUM(): in this multi-currency org an aggregate converts
        // amounts out of the proposal's currency (e.g. CAD), which would skew the threshold.
        Map<Id, Decimal> result = new Map<Id, Decimal>();
        for (QuoteLineItem line : [
            SELECT QuoteId, TotalPrice, Product_Purchase_Price__c
            FROM QuoteLineItem WHERE QuoteId IN :quoteIds
        ]) {
            Decimal gp = result.containsKey(line.QuoteId) ? result.get(line.QuoteId) : 0;
            gp += (line.TotalPrice == null ? 0 : line.TotalPrice)
                - (line.Product_Purchase_Price__c == null ? 0 : line.Product_Purchase_Price__c);
            result.put(line.QuoteId, gp);
        }
        return result;
    }

    @TestVisible
    private static Boolean isHighRisk(String reason) {
        if (String.isBlank(reason)) {
            return false;
        }
        for (String fragment : HIGH_RISK_REASONS) {
            if (reason.containsIgnoreCase(fragment)) {
                return true;
            }
        }
        return false;
    }
}
