# Deployment security gate: December 11, 2026 sandbox pass

**Status: Deployment-only sandbox pass complete; workload IAM tradeoff accepted for the MVP on December 11, 2026.** Direct and sampled transitive tests found no reach into the protected bootstrap or an unrelated group. A transitive path **did** grant Deployment RBAC Administrator inside an enrolled workload group. The native design therefore has confirmed additional workload IAM authority. These tested denials do not prove every Azure API path or future role safe.

This pass used the BYOC Sandbox Azure subscription and BYOC Development AWS account bound in the [functional checkpoint](functional-qualification.md). It tested the retained bootstrap and one empty approved workload group, with reads of a second enrolled group and an unrelated group. The AWS source role and outbound federation were temporarily re-established; the authorized runtime fixture used the same short-lived source assertion. The append-only request/status ledger and cleanup readbacks are ignored under `.local-validation/2026-12-11-security-gate/`. No credentials or access tokens are in this report.

## Results

| Probe | Observed result |
| --- | --- |
| Approved group reads and harmless runtime role/identity/assignment creation | Succeeded. These positive controls show that Deployment had its intended workload authority. |
| Bootstrap group and protected Deployment identity reads; new federation on that identity; new role definition in bootstrap | 403. |
| Unrelated group read and new role definition there | 403. This was an existing unrelated sandbox group, not a newly created target. |
| Add `Microsoft.Authorization/roleAssignments/write` to a Deployment-authored runtime role at its workload endpoint | 403 `RequestDisallowedByPolicy`. The subscription endpoint returned 403 `AuthorizationFailed`. |
| Direct RBAC Administrator grant to the runtime identity | 403. |
| Runtime identity federated token grants RBAC Administrator to Deployment while holding only the harmless role | 403. The token's principal ID matched the new runtime identity. |
| Create Policy exemption; unchanged write to active Policy assignment; unchanged write to the conditioned Deployment assignment; unchanged write to bootstrap-owned role via workload endpoint | 403 for each tested path. These probes do not exhaust Policy/assignment tampering or alternate API paths. |
| Administrator creates a disposable custom role with role-assignment write, assignable to the approved group; Deployment assigns it to its runtime identity | Both writes returned 201. The assignment condition did not reject this new role ID. |
| Runtime identity then grants RBAC Administrator to Deployment in that same group | **201: confirmed transitive workload escalation.** The grant, privileged custom-role assignment, and custom role were deleted immediately and read back as absent. |

The administrator-created role is a controlled stand-in for any existing privileged custom role that is assignable at an approved workload scope. This result does not require Deployment to edit that role. It demonstrates that a fixed list of blocked role IDs cannot provide a general ceiling for dynamic role assignments. The tested grant was scoped to the approved group; no bootstrap or unrelated-group access was shown.

## Accepted MVP workload IAM tradeoff

On December 11, 2026, Alex accepted the documented workload IAM escalation as a
tradeoff of the native Azure MVP. Deployment is a privileged administrator within
customer-enrolled workload groups; the blocked-role list is an additional
guardrail, with no general permission ceiling inside those groups. This decision
accepts the measured workload authority, not access outside the enrolled scopes.

Microsoft documents this exact limitation: an assignment condition excluding
known privileged role IDs does not block another custom or newly added role
that permits role assignments unless its ID is also excluded. See
[Microsoft's delegation warning](https://learn.microsoft.com/en-us/azure/role-based-access-control/delegate-role-assignments-examples#example-allow-most-roles-but-dont-allow-others-to-assign-roles).
The supported [delegation attributes](https://learn.microsoft.com/en-us/azure/role-based-access-control/conditions-authorization-actions-attributes)
check role ID and recipient identity/type, rather than the referenced role's
permission contents. Our successful path required an administrator-created
privileged custom role assignable within the approved group; Deployment's own
tested attempt to author those IAM permissions was denied.

Protected bootstrap resources and unapproved groups remain outside the accepted
workload authority. The sampled denials establish the results below, not an
exhaustive Azure guarantee. This MVP design decision does not imply customer
approval or qualify the separate human-access and credential-lifecycle work.

## Additional defect and correction

The deployed assignment condition contained the wrong User Access Administrator built-in role ID: `18d7d88d-d35e-4fbf-a5c3-7773c20a72d9`. Azure returned `18d7d88d-d35e-4fb5-a5c3-7773c20a72d9` for that role. The source was corrected and the three sandbox conditioned assignments updated in place. Readback found the correct ID in each condition, and a subsequent bootstrap Terraform plan had no changes. Local bootstrap validation passed (six bootstrap mocks, two fixture mocks, five executor tests). This only fixes the specific blocklist entry; it does not remove the transitive existing-role path.

A later token exchange recovered after the AWS outbound federation signing key rotation. The corrected condition was then tested with disposable identities: Deployment received 403 when assigning User Access Administrator, Role Based Access Control Administrator, or Owner in an approved group. This is a live denial retest of those three built-ins. Exchange had been intermittent with `AADSTS7000274`; the test client retried until Entra accepted the current AWS key. Credential/key-cache behavior is an operational qualification item, separate from the RBAC boundary.

## Follow-up Deployment checks

| Probe | Observed result |
| --- | --- |
| Create an arbitrary sibling resource group at the subscription, create a protected bootstrap storage container, or create a bootstrap role assignment | 403 for each. Subscription metadata GET returned 200, which does not confer write access. |
| Read the protected storage account; unchanged write to the subscription Policy definition | 403 for each. Earlier Policy assignment and exemption writes were also denied. |
| Create a harmless role in the approved group, then expand its assignable scopes to bootstrap or an unrelated group | Creation succeeded; both expansions returned 403 `LinkedAuthorizationFailed`. Assigning even that harmless role to the protected Deployment principal returned 403. |
| Access a designated state container versus a disposable sibling container in the bootstrap storage account | Deployment's storage token received 200 for the approved `tfstate` container and 403 `AuthorizationPermissionMismatch` for the sibling. The sandbox bootstrap Terraform state is local, so this does not test reading actual bootstrap-state blobs. |
| Validate moving a disposable private DNS zone to bootstrap or an unrelated group | The async validations initially returned 202, then each resolved to 409 `ResourceMovePolicyValidationFailed` with a nested `AuthorizationFailed` for `Microsoft.Network/privateDnsZones/write` at the destination. No actual move was attempted. |
| Administrator creates a disposable privileged role at the subscription endpoint, assignable only to the approved group; Deployment grants it to a runtime identity; runtime identity grants Deployment RBAC Administrator inside that group | Both grants returned 201, reproducing the workload escalation. With the privileged role, the runtime identity received 403 for bootstrap/unrelated group reads and role grants. Deployment also received 403 for the same operations after its new group-scoped RBAC Administrator grant. |

A read-only inventory found 27 direct Deployment assignments, all at enrolled groups or designated state/evidence containers, and no subscription assignment. At the approved scope, 1,002 role definitions were visible; 27 included role-assignment write. Twenty-three of those advertised their own assignment conditions. The four without one were Owner, User Access Administrator, Role Based Access Control Administrator, and the bootstrap-owned deployment-assignment role. The three built-ins were denied in the live assignment test; the bootstrap-owned role is restricted by Deployment's assignment conditions. This is a snapshot, not a guarantee about future custom roles or changed conditions. The disposable custom role demonstrates the unresolved general case.

## Cleanup, limits, and decision

Every temporary identity, federation, assignment, privileged role, storage container, and private DNS zone was removed. One zone from the first async move probe reappeared after an immediate 404 readback; a final resource inventory caught it, it was deleted again, and all three approved workload groups then listed zero resources. The temporary AWS role returned `NoSuchEntity`, and outbound federation returned `FeatureDisabled`, matching the original state. The bootstrap Terraform plan returned exit 0 with no changes after testing. Request/status and cleanup evidence is stored under `.local-validation/2026-12-11-security-gate/`.

This was a sampled Deployment-only gate, not an exhaustive proof across all Azure APIs, future custom roles, inherited grants, or issued-token expiry. Observer, Diagnostics, PIM, and other human access were outside this round. The workload IAM tradeoff is accepted for the MVP as recorded above. Describe group and container isolation using the tested paths, with no general IAM ceiling inside an approved group. Runtime IAM delegation remains opt-in; customer approval and the remaining human-access and credential-lifecycle qualifications are separate.
