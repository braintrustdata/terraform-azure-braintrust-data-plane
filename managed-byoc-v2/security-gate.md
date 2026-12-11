# Deployment security gate: December 11, 2026 sandbox pass

**Status: open.** Direct tests found no reach into the protected bootstrap or an unrelated group. A transitive path **did** grant Deployment RBAC Administrator inside an enrolled workload group. The native design therefore has confirmed additional workload IAM authority. This result is not evidence of an escape beyond the enrolled group, and it is not security acceptance of the MVP.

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

## Additional defect and correction

The deployed assignment condition contained the wrong User Access Administrator built-in role ID: `18d7d88d-d35e-4fbf-a5c3-7773c20a72d9`. Azure returned `18d7d88d-d35e-4fb5-a5c3-7773c20a72d9` for that role. The source was corrected and the three sandbox conditioned assignments updated in place. Readback found the correct ID in each condition, and a subsequent bootstrap Terraform plan had no changes. Local bootstrap validation passed (six bootstrap mocks, two fixture mocks, five executor tests). This only fixes the specific blocklist entry; it does not remove the transitive existing-role path.

A second live token exchange to test the built-in role directly failed with Entra `AADSTS7000274` (signature verification after the temporary AWS federation was recreated). No built-in role assignment was attempted in that second pass. The corrected condition therefore has source, live-condition, and plan evidence, but **no successful retest of its effective denial**.

## Cleanup and remaining gate

All disposable Azure identities, federation, roles, and assignments returned 404 on readback. All three approved workload groups were empty. The temporary AWS role returned `NoSuchEntity`, and outbound federation returned `FeatureDisabled`, matching the prior state. The bootstrap Terraform plan returned exit 0 before and after the condition correction. No assertion file or test job remains. Previously issued Azure tokens were not independently tracked through expiry; removing federation blocks new exchange, not immediate revocation of issued tokens.

The direct matrix was sampled, not exhaustive. Still needed: alternative definition endpoints and assignable-scope changes, existing privileged built-in roles, account/storage and bootstrap-state mutations, resource moves, more Policy/exemption paths, inherited grants, and alternate human access. The User Access Administrator correction requires a live denial retest when federation is healthy. The product decision is whether documented workload IAM escalation is acceptable under the native MVP contract; the MVP should not claim an independent human approval boundary until alternate-access paths are measured. Keep runtime delegation opt-in and customer security acceptance open.
