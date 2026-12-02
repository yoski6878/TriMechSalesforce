# Send to OM: Production release package (from TrimechUAT)

Everything here was retrieved from **TrimechUAT** on 2026-12-02. **It has not been deployed.**

## Contents
| Type | Components |
|---|---|
| New Opportunity fields (13) | Approximate_Revenue, CPE_Order, Custom_Service, License_Key_Contact_Ids / Names / Netsuite_Ids, Media_Order_Learning_Voucher_Contact, OEM_Agreement_Type, Planned_Project_Hours, Previous_VAR, Project_Internal_Cost, Service_Notes, Services_Outsourced |
| Changed fields (4) | Payment_Type__c (adds COR/COC/ICT Form, help text), Provide_current_SN_we_are_adjusting__c (label), SolidProfessor_Contact__c and SolidProfessor_Contact_NetSuite_ID_IO__c (labels: DXP Contact) |
| Apex | BridgeITOpportunityEventHandler (changed), OpportunityLineItemCPEService(+Test), TrainingCourseDateParserAction(+Test) |
| Trigger | OpportunityLineItem_CPE_Trigger |
| Flows | Opportunity_Screen_Flow_View_Edit_Order_Mgmt_Fields = **UAT active v34**; Opportunity_Before_Save_Training_To_Order_Mgmt = UAT active v1 |

## Important: the screen flow is v34, not v35
UAT's *latest* version of the screen flow is **v35 (Obsolete)**, and it is missing the training prefill.
A normal `sf project retrieve` returns v35. The file here is **v34**, read by version through the Tooling API.
**Don't refresh it with a normal retrieve.**

Deploying v34 also activates the contact-handling refactor in Production's unactivated drafts v16–18
(Luigi Fumagalli). Confirm with Luigi first.

## Not included: do these by hand in Production
- Record types (Lead, Opportunity, Opportunity_Read_Only): add the new picklist values, and set the
  5 "on this order?" / Forms defaults to No. **Don't deploy the UAT record type files**: they would remove the
  LeadSource values Bing ad, Paid Ad and Partner - HP.
- Field-level security for the 13 new fields (see the access plan in the PR).

## Deploy (when approved)
```
sf project deploy start -o TrimechProd --source-dir force-app --dry-run \
  --test-level RunSpecifiedTests \
  --tests OpportunityLineItemCPEServiceTest --tests TrainingCourseDateParserActionTest \
  --tests BridgeITOpportunityEventHandler_Tests
```
Run with `--dry-run` first, then without it. Rollback: `prod-backups/send-to-om-pre-deploy-20261202-065535/`.
