# Send to OM: Production state after the release (2026-12-02)

Retrieved from TrimechProd right after the Send to OM release was deployed and activated.
Use it as the "known good" post-release snapshot. To roll the release back, use
`../send-to-om-pre-deploy-20261202-065535/` instead.

## What was deployed
- Validation: deploy ID 0AfPZ000004LXJd0AO. Dry run with RunSpecifiedTests (OpportunityLineItemCPEServiceTest,
  TrainingCourseDateParserActionTest, BridgeITOpportunityEventHandler_Tests): 10 tests, 0 failures.
- Quick deploy: deploy ID 0AfPZ000004LXLF0A4. 25 components, 0 errors.
- Source: `release-packages/send-to-om-20261202/` (UAT; screen flow = UAT active v34).

## Production state captured here
- Screen flow `Opportunity_Screen_Flow_View_Edit_Order_Mgmt_Fields`: **active v19**. Its content is UAT v34;
  the only difference is empty displayField and object tags. Production deployed it as Draft, so it was activated
  through the Tooling API after the deploy.
  Previous active versions: v15 before release day, then v18, which was activated by hand at 12:39 UTC today.
- `Opportunity_Before_Save_Training_To_Order_Mgmt`: active v1.
- Apex classes, trigger and 17 fields: byte-identical to the release package.
- `profiles/` and `permissionsets/` are retrieved together with the Opportunity fields in `package.xml`, so they
  hold field-level security for those fields only. Don't deploy them as-is: profile retrieves also carry
  other profile settings.

## FLS on the 13 new fields at snapshot time
- Edit: profiles System Administrator (Admin), Sales Manager, Software Client Rep and Software New Logo Rep;
  permission set Customer_Service_Agent.
- Read: profile CopilotForSalesIntegrationProfile; permission sets sfdc_a360_sfcrm_data_extract and sfdc_archive_job_driver.
- Every other profile and permission set from the FLS plan still has **no access**.

## Reverting only the screen flow
Reactivate v18 (or v15) in Setup > Flows > View/Edit Order Mgmt Fields > Versions.
