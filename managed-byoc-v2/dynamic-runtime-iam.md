# Dynamic runtime IAM boundary: sandbox decision

[Back to overview](README.md) · [Validation record](validation.md)

**December 9, 2026: native guardrail probe passed for role contents, but the
end-to-end authorization boundary remains unqualified.** Keep
`enable_experimental_runtime_iam = false` for customer use. The bootstrap-first
workload resource group and separate protected state are still the intended
ordering; this experiment did not exercise AKS or human support roles.

## Requirement and observed failure

Deployment must create and edit runtime custom roles as the workload changes,
without a fixed list of expected runtime role IDs in bootstrap. It must not gain
RBAC administration by modifying one of those roles or assigning a privileged
role to an identity it controls.

The earlier chunk 7 test proved the latter route: Deployment edited an
allowlisted runtime role to add `Microsoft.Authorization/roleAssignments/write`.
The assigned runtime identity then granted RBAC Administrator to Deployment in
the workload group. The test grant and temporary access were removed. The
bootstrap group remained protected in that test.

## December 9 policy probes

The probes ran as the sandbox Azure administrator against disposable role
definitions. Each policy definition, policy assignment, and role was removed.
The append-only local evidence is under ignored
`.local-validation/2026-12-09-dynamic-runtime-iam/`; it contains UTC timestamps,
HTTP statuses, Azure request IDs, rules, and probe code. It contains no JWTs.

| Probe | Result | Meaning |
| --- | --- | --- |
| Subscription policy targeting a disposable role name; ordinary DNS-read role creation | 201 | Azure Policy evaluated the role-definition request without blocking the allowed action. |
| Same role updated with `roleAssignments/write` | 403 `RequestDisallowedByPolicy` | Azure Policy can inspect role-definition permission arrays at write time. |
| Workload-group policy without a role-name filter; renamed role with an additional DNS-read action | 201 | The rule allowed a dynamic name and an ordinary permission update. |
| Same role updated with exact RBAC write, `Microsoft.Authorization/*`, or `*` | Three 403 `RequestDisallowedByPolicy` responses | The tested rule denied those forms regardless of the role's new name. |

The second rule denied any `Microsoft.Authorization/` action or any action
containing `*` in `Actions` or `DataActions`. This is a narrow proof of policy
mechanics, **not** a complete privilege policy: other Azure operations can
cross identity or data boundaries, and the probes used the administrator rather
than the Deployment token. We have not tested alternate role-definition API
versions, all permission-block layouts, policy tampering, or a full Terraform
runtime-role lifecycle with the policy installed.

## Assignment eligibility remains the blocking gap

Azure's role-assignment request fields exposed to Azure Policy are the role
definition ID, principal ID/type, scope, and assignment metadata. The documented
RBAC assignment-condition attributes likewise include role definition ID and
principal attributes, not the referenced role's current permission contents.
Neither mechanism can express: “allow assignment of any new runtime role only
when its definition is currently safe.” A policy that denies a few known
administrator role IDs leaves other built-in and customer-defined roles open;
an allowlist of runtime role IDs in bootstrap contradicts the dynamic-role
requirement and still needs protection against subsequent role edits.

Therefore the tested role-content policy alone does not justify giving
Deployment `roleAssignments/write`. The current experimental assignment-manager
grant must remain disabled. The positive role-definition probe does not turn
chunk 7 into a pass.

## Candidate to validate next

1. Customer bootstrap establishes the dedicated workload group, protected
   identities/state, and a policy that blocks unsafe runtime-role permissions.
   Deployment may author workload-scoped runtime definitions. Policy and its
   exemptions must be outside Deployment's effective control.
2. A separately hosted assignment controller, with credentials inaccessible to
   Deployment and workloads it can alter, validates each requested role
   definition, principal, and scope. It creates/removes runtime assignments
   with its own constrained authority. Runtime role IDs are discovered from the
   requested Terraform output or inventory and checked at request time, not
   predeclared in bootstrap.
3. The controller rejects grants to Deployment, protected support/activation
   principals, users, and groups. Its own assignment authority should also
   carry Azure RBAC conditions where they can constrain principal and scope.
   Role-content checks remain necessary because the conditions cannot inspect
   the referenced definition.
4. The continuously enforced role-definition policy prevents a role from being
   widened after controller approval. The controller must fail closed on
   missing definitions, policy/exemption drift, or ambiguous ownership. It must
   journal decisions and support safe retry/removal after interrupted runs.

This is a proposed control split, not an implemented or accepted broker. The
controller's hosting, authentication, Terraform integration, recovery, and
customer ownership need design. A controller running in infrastructure that
Deployment can edit would not be an independent authority.

## Acceptance before Terraform delegation changes

- Prove the role-content rule with Deployment's federated identity, dynamic
  role IDs, allowed edits, direct IAM and wildcard edits, multiple permission
  blocks, scope changes, and policy/exemption tampering attempts. Test both
  workload and subscription role-definition endpoints and relevant API versions.
- Prove the assignment controller can create/update/remove legitimate runtime
  grants while Deployment cannot directly assign RBAC Administrator, Owner, or
  an arbitrary customer-defined privileged role, including through a
  caller-controlled runtime identity.
- Repeat the prior protected bootstrap/support mutation matrix and Terraform
  create/update/destroy/no-change lifecycle under the separated authorities.
  Preserve request IDs and an append-only journal; verify cleanup and recovery.
- Only after those gates pass, change bootstrap Terraform to install the
  approved guardrails and remove its fixed `runtime_role_definition_ids`
  requirement. Update the runtime fixture and documentation with a passing
  live record. Keep actual human Observer/Diagnostics and two-hour activation
  qualification separate.

Azure references: [role-definition permissions](https://learn.microsoft.com/en-us/azure/role-based-access-control/role-definitions), [assignment condition attributes](https://learn.microsoft.com/en-us/azure/role-based-access-control/conditions-authorization-actions-attributes), [Azure Policy array rules](https://learn.microsoft.com/en-us/azure/governance/policy/how-to/author-policies-for-arrays), and [Policy alias mechanics](https://learn.microsoft.com/en-us/azure/governance/policy/concepts/definition-structure-alias).
