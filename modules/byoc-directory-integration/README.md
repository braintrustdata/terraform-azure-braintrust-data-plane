# Entra directory integration

[Architecture and authority](../../managed-byoc-v2/directory-integration.md) · [Example inputs](../../examples/byoc-directory-integration/README.md)

**Historical module. Do not apply.** This two-package example predates
[sign-in-only enrollment and native PIM](../../managed-byoc-v2/directory-integration.md).
Its interactive application, eligibility policy and regional output differ
from the current design. The notes below describe the earlier module.

**Earlier configuration.** This module contains directory configuration, without
engineer credentials, user assignments, Azure roles or a running activation service.

## Installation sequence

Use the same customer-owned remote state for all three phases. Review each plan
before advancing. Keep application IDs, approval mode and callback host stable.

| Phase | Terraform manages | Before advancing |
| --- | --- | --- |
| `register` | [Groups and Member policy](groups.tf), [catalog and administrative package policies](catalog.tf), [callback application and extensions](extensions.tf) | Verify the new empty groups, owners, source organization and notification recipients. Link the extensions below. |
| `integrate` | [Policy verification](readiness.tf) and the [Eligible Member association](eligibility.tf) | Check the package has exactly one eligible grant, no active member grant, and no assignments. Confirm the live Member policy matches the selected mode. |
| `delegate` | [Enterprise applications, Observer sign-in assignment and catalog role](delegation.tf) | Verify publisher, principals, consent requirements and effective access. Review the regional handoff separately. |

Before delegating, inspect the entire catalog. It should contain exactly
two packages. Observer should grant only Member on the Observer group,
and Diagnostics only Eligible Member on the Diagnostics group. Check for
additional policies and grants. The assignment application can manage
assignments for every package added to this catalog, including future ones.

In the Entra admin center, open PIM for Groups, select the new Diagnostics group
and edit the **Member** activation settings. Match the extension IDs and URLs
against `registration`. Require preapproval in **Enabled** mode. For
`customer`, also require native approval by the designated customer group and
enable the separate postapproval extension. Preserve MFA, ticket, justification
and the two-hour maximum. Do not change Owner or tenant defaults.

Linking is a customer portal step. Terraform registers the extensions and reads
the [policy rules through Microsoft Graph beta](https://learn.microsoft.com/en-us/graph/api/resources/unifiedrolemanagementpolicycustomextensionrule?view=graph-rest-beta).
That API is subject to change and unsupported for production use.
A mismatch in the checked links, duration, activation requirements or
approval settings stops integration. Terraform does not continuously enforce
the policy or revoke earlier grants.

The [Member policy](groups.tf) sets distinct limits for eligible membership
(90 days), administrator-assigned active membership (15 days) and engineer
activation (two hours). The runtime applications receive no administrative
assignment role in PIM. Restrict direct membership changes to trusted
custodians and monitor them separately.

The earlier interactive application has no role in the current activation
workflow. Test allowed and denied activations and removal with an isolated
Guest and no workload grants. Confirm that an unavailable check
blocks activation. In customer approval mode, test with separate people and
verify that closing the incident while approval is pending prevents access.

## Outputs and maintenance

| Output | Available from | Who uses it |
| --- | --- | --- |
| `registration` | `register` | The directory administrator verifies the extension IDs and endpoints. Braintrust verifies the callback URI and token audience. |
| `support_configuration` | `delegate` | Braintrust registers the customer tenant, support groups, catalog, packages, policies, applications and approval mode. |
| `regional_support` | `delegate` | The subscription administrator passes the full output (tenant, group and service principal object IDs) to [each regional bootstrap](../../examples/byoc-bootstrap/README.md#directory-managed-support). |

Share only the reviewed `registration` and `support_configuration` values with
Braintrust through an authenticated channel. Keep Terraform state and
installer credentials under customer control.

Never adopt existing directory objects by name. Check for overlapping connected
organizations before installation. Group enrollment in PIM is
[irreversible for that group](https://learn.microsoft.com/en-us/entra/id-governance/privileged-identity-management/groups-discover-groups).
After interruption, compare directory and state before retrying. The eligibility
association uses a create-only Graph action. Inspect the existing association
before any replay. Do not step phases backward to suspend access or destroy the
configuration to remove an engineer. Review [revocation](../../managed-byoc-v2/directory-integration.md#enrollment-and-removal)
and retire all regional bindings before retiring directory objects.
