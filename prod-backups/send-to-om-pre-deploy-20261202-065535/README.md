# Send to OM: Production backup before deploy

Retrieved from **TrimechProd** on 2026-12-02 06:56 EST, before the Send to OM release.
Nothing was deployed when this backup was taken.

## What's saved here
The current Production versions of everything the release overwrites:

- `classes/BridgeITOpportunityEventHandler`
- `flows/Opportunity_Screen_Flow_View_Edit_Order_Mgmt_Fields`: Production **active version 15**.
  A normal retrieve returns a flow's *latest* version, which in Production is an unactivated
  **draft v18** (Luigi Fumagalli, May 2026). v15 was read by version through the Tooling API and
  converted to XML. The converter was checked against two versions retrieved in full and matched exactly.
  The v18 draft is kept for reference as `…-v18-draft.flow-meta.xml.txt` (renamed so it can't be deployed).
- `layouts/`: the Opportunity Lead, Opportunity, and Read-Only for Reps layouts
- `objects/Opportunity/recordTypes/`: Lead, Opportunity, Opportunity_Read_Only, including the
  picklist values and defaults for Payment Type, LeadSource and the "on this order?" and Forms fields
- `objects/Opportunity/fields/`: Payment_Type__c, Provide_current_SN_we_are_adjusting__c,
  SolidProfessor_Contact__c, SolidProfessor_Contact_NetSuite_ID_IO__c, ACR__c, Tenant__c, LeadSource,
  Is_software / Training_on_PO / Are_services / Are_hardware "on this order?", Forms__c,
  Does_this_order_require_ITAR_Compliance__c

`Opportunity.object-meta.xml` came along with the retrieve. It's for reference only; don't deploy it.

## Rollback
1. **Screen flow:** in Production, open *Opportunity_Screen_Flow_View_Edit_Order_Mgmt_Fields*,
   then activate **version 15**. That's faster and safer than redeploying the flow.
2. **Deactivate** the flow *Opportunity_Before_Save_Training_To_Order_Mgmt*. Salesforce can't
   delete an active flow.
3. **Restore the changed components and remove the new ones** in one deploy, from this folder:

   ```
   sf project deploy start -o TrimechProd \
     --metadata-dir <mdapi build of this folder> \
     --post-destructive-changes rollback/destructiveChangesPost.xml \
     --test-level RunSpecifiedTests --tests BridgeITOpportunityEventHandler_Tests
   ```

   Use `rollback/package.xml` as the manifest. Run with `--dry-run` first.
4. **Data loss warning:** `destructiveChangesPost.xml` deletes the 13 new Opportunity fields.
   Values entered in them are lost; deleted fields stay recoverable from *Deleted Fields* for 15 days.
   Export the field values before deleting if anyone has used them.
5. If the release changed record types or field-level security by hand, undo those by hand, using
   the saved record type files here as the reference.
