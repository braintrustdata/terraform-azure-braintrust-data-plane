# Entra directory integration

[Architecture and authority](../../managed-byoc-v2/directory-integration.md) · [Example inputs](../../examples/byoc-directory-integration/README.md)

**Design preview.** Install once per customer directory, independently of the regional bootstrap. This module configures groups, packages, sign-in consent and incident checks. Engineers submit activation requests in Microsoft Entra PIM.

## Installation sequence

Use one durable customer-owned remote state for all phases. Review each plan. Keep publisher IDs, callback host and approval mode stable.

Inventory connected organizations first. Microsoft allows one partner record
for a given publisher identity source. If it already exists, supply
`existing_connected_organization_id`. The module reads and verifies its
proposed state and exact publisher tenant without adopting or changing it.
Keep its owner and state separate. Leave this input null to create a new
connection when that publisher is absent.

| Phase | Terraform manages | Before advancing |
| --- | --- | --- |
| `register` | Groups, Member policy, three package policies, enrollment enterprise application with sign-in consent, callback application and extensions | Verify owners, publisher, Enroll role, catalog contents and notifications. Link the incident checks below. |
| `integrate` | Policy verification and Diagnostics Eligible Member association | Check the exact enabled callback links and approval group. Diagnostics must contain only Eligible Member, with no active membership or engineer assignment. |
| `delegate` | Assignment enterprise application and catalog assignment-manager role | Review all package bindings and policies before enabling assignment authority. Review regional bindings separately. |

In Entra PIM for Groups, select the Diagnostics group and edit **Member** settings. Match extension IDs and URLs to `registration`. Require preapproval in **Enabled** mode. For `customer`, require approval by the designated customer group and the separate postapproval extension. Preserve MFA, ticket, justification and the two-hour activation maximum. Leave Owner and tenant defaults unchanged.

Terraform registers extensions and verifies their links through [Microsoft Graph beta](https://learn.microsoft.com/en-us/graph/api/resources/unifiedrolemanagementpolicycustomextensionrule?view=graph-rest-beta). Linking remains a customer portal step. The verification API is a preview dependency. A checked mismatch stops integration. Terraform does not continuously enforce the policy or revoke earlier grants.

## Review the authority

The dedicated catalog must contain exactly these packages.

| Package | Sole resource grant | Default assignment lifetime |
| --- | --- | --- |
| [Enroll](onboarding.tf) | Enroll role on the enrollment application | One hour |
| Observer | Member on the Observer group | 90 days |
| Diagnostics | Eligible Member on the Diagnostics group | 90 days |

Explicit administrative schedules can differ from the defaults. Braintrust bounds verification windows and keeps Diagnostics package coverage within Observer coverage. These cross-package requirements belong to the enrollment workflow.

The [Member policy](groups.tf) allows permanent eligibility so package renewals do not leave an independently expiring eligibility behind. The Diagnostics **package still expires**. Verify withdrawal of eligibility and active membership separately, including any direct assignments. Engineer activation is separately capped at two hours. Administrator-assigned active membership retains its separate 15-day maximum. The assignment application receives no PIM administrator role.

The [enrollment application](delegation.tf) requires assignment and receives only the sign-in scopes `openid` and `profile`. Temporary Enroll access precedes linked identity verification. Observer is granted only after verification. Activation uses native PIM and requires no delegated scheduling permission for a Braintrust application.

The customer administrator must check for unrelated packages, grants and policies before delegation. Terraform checks the configured resources and does not continuously audit additions to the catalog.

Before binding workload access, qualify first use, allowed and denied native activation, unavailable callbacks, withdrawal and expiry. Customer approval qualification needs separate engineer and approver operators. Review recovery for a Guest blocked after its final package is removed.

## Outputs and maintenance

| Output | Consumer |
| --- | --- |
| `registration` | Directory administrator and Braintrust verify extension IDs, endpoints, registration URI and token audience. |
| `support_configuration` | Braintrust registers the directory, application IDs, three packages and selected activation mode. |
| `regional_support` | Subscription administrator passes the complete object to each regional bootstrap. It includes the assignment, enrollment and callback service principal IDs protected from Deployment's direct assignment changes. |

Share reviewed identifiers through an authenticated channel. Retain state and installer credentials under customer control. No engineer credential belongs in Terraform.

## Existing installations

This preview assumes a new installation or an explicitly reviewed migration.
The [state address move](moved.tf) preserves the existing managed partner
connection when using the default creation path. It does not migrate an
earlier support installation.

1. Inventory the owning state, catalog, groups, applications, consent,
   active assignments, pending requests and regional role grants. Keep
   an existing connection under its original owner. Never adopt by name.
2. Review the dedicated enrollment client and Enroll role with the publisher.
   An earlier scheduling client cannot serve as the enrollment application.
   Keep its principal protected in every regional bootstrap until retired.
3. Reconcile finite eligibility and existing assignment expiry with the
   directory administrator. Review policy changes separately. Do not apply
   the new root over objects owned elsewhere or accept an unexplained
   replacement. Treat [enabling PIM for a group](https://learn.microsoft.com/en-us/entra/id-governance/privileged-identity-management/concept-pim-for-groups)
   as permanent when planning recovery.
4. Verify access and recovery before retiring older grants. To suspend
   access, follow the [regional withdrawal steps](../../examples/byoc-bootstrap/README.md#directory-managed-support)
   and review [active sessions](../../managed-byoc-v2/diagnostics.md#audit-and-customer-revocation).
   Never step phases backward to suspend access.

## Recover an uncertain Enroll association

Enroll and Diagnostics use create-only association requests. Inspect the
owning state and the parent package before retrying either request.
An individual Enroll grant lookup can return a missing resource even when
the package already contains the grant. If a prior POST succeeded without a saved receipt,
enumerate the package grants and verify the exact role, application and root
scope. Supply that one Graph ID as `existing_enrollment_role_scope_id` to
resume without another POST. The package readback must still pass. Do not
supply an ID merely to bypass a missing or extra grant. Keep the
reconciled input stable. If Diagnostics lacks a saved receipt, pause for
customer administrator review. The Enroll recovery input applies only to
the enrollment application.
