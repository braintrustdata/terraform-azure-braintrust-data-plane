# Dynamic runtime IAM boundary: sandbox decision

[Back to overview](README.md) · [Validation record](validation.md)

**December 9, 2026: the sandbox split-authority run passed the tested runtime
grant and escalation paths, but customer rollout remains unqualified.** Keep
the sandbox runtime IAM mode disabled for customer use. The bootstrap-first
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
than the Deployment token. These were preliminary probes; the later follow-up
below tested Deployment enforcement, a second API version, policy tampering,
and a Terraform runtime-role lifecycle. Azure rejected the attempted
multiple-block variant as malformed, so that case remains unproven.

## Split-authority sandbox follow-up

The later run installed a workload-group policy, gave Deployment runtime-role
authoring without assignment authority, and federated a separate protected
controller identity from a different AWS source role. A standalone
[controller script](../scripts/runtime-assignment-controller.py) checked the live
policy rule and exemptions, role definition, workload identity, protected
principals, and deterministic assignment before creating or removing a grant.
The controller was run as a separate trusted test process; hosting and admission
into that process are not implemented.

| Test | Observed result |
| --- | --- |
| Deployment Terraform create and harmless role edit | Role and identity created; no direct assignment. The edit succeeded. An immediate plan showed the old description, then a bounded read-only retry returned no changes. |
| Controller grants | A DNS-read role and a second role with an unlisted, newly generated ID were granted and removed. Repeated ensure/remove calls were idempotent. |
| Direct and transitive escalation | Deployment's direct RBAC Administrator attempts and the caller-controlled runtime identity's attempt returned 403 `AuthorizationFailed`. Exact IAM and tested wildcard role edits returned 403 `RequestDisallowedByPolicy`, including through an older role-definition API. |
| Separate trust | Deployment could not edit the controller federation or policy assignment, exchange its AWS assertion into the controller identity, or assume the controller AWS source role. |
| Controller rejection | Built-in RBAC Administrator, an unassigned privileged custom role, a protected Deployment recipient, and an out-of-scope recipient were rejected. |
| Multiple permission blocks | Azure returned 400 `RoleDefinitionMultiplePermissionsNotAllowed`; this was not an authorization denial or a supported bypass probe. |

The raw append-only journals and sanitized request IDs are retained under ignored
`.local-validation/2026-12-09-dynamic-runtime-iam2/`. The runtime fixture was
destroyed under Deployment after the controller removed its assignment; its
role and identity were read back absent. AWS test roles were deleted and the
account's original disabled outbound-federation setting restored. The temporary
Azure bootstrap controller/policy resources were retired through a reviewed
eight-resource plan; final Terraform and cloud readback are recorded in the
[validation record](validation.md).

This is an **isolated mechanism proof**, not an approved customer boundary. The
controller's Azure role can manage assignments for unprotected service
principals in the workload group; its application code is therefore a
security-critical gate. The sandbox ran both AWS source roles from the same
administrator workstation, so it did not prove production executor isolation.
The rule blocks Authorization and wildcard role actions, not every Azure path
to workload data or privilege. There is no hosted controller, authenticated
request API, Terraform/Outpost orchestration, durable operation audit sink,
automatic credential renewal, or customer recovery workflow. AKS and actual
human support roles were not exercised.

## Running the sandbox controller

Bootstrap outputs the protected `assignment_controller` identity, policy IDs,
and workload scope. The trusted test runner builds a protected JSON config from
those outputs and the protected principal IDs. Deployment Terraform outputs `assignment_request` containing the
role definition ID, workload identity resource ID, and principal ID. The trusted
runner obtains a fresh assertion from the **separate controller AWS role** and
invokes:

```bash
python3 scripts/runtime-assignment-controller.py ensure \
  --config <protected-controller-config.json> \
  --request <assignment-request.json> \
  --assertion-file <fresh-controller-assertion.jwt> \
  --journal <append-only-events.jsonl>

python3 scripts/runtime-assignment-controller.py remove \
  --config <protected-controller-config.json> \
  --request <assignment-request.json> \
  --assertion-file <fresh-controller-assertion.jwt> \
  --journal <append-only-events.jsonl>
```

The config requires `subscription_id`, `tenant_id`, `controller_client_id`,
`workload_scope`, `policy_assignment_id`, `policy_definition_id`, and
`protected_principal_ids`. It is trusted controller configuration, not a
Deployment-produced request. The assertion file and journal belong outside
Deployment's filesystem and Terraform state. Remove the assignment before
Terraform destroys its role or principal. A failed policy check also blocks
removal; customer/bootstrap authority must handle recovery in that case.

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

Therefore the role-content policy alone does not justify giving Deployment
`roleAssignments/write`. The split-authority sandbox run addressed the tested
assignment path by keeping that permission on the separate controller identity.
The failed direct-assignment mode and fixed role-ID list have been removed
from the current preview code.

## Target production control split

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

The split is implemented only as a sandbox bootstrap mode and local CLI.
The controller's production hosting, request authentication, Terraform/Outpost
integration, recovery, and customer ownership still need design. A controller
running in infrastructure that Deployment can edit would not be an independent
authority.

## Remaining acceptance for customer use

- Host the controller where Deployment cannot change its code, credentials,
  request admission, logs, or policy configuration. Authenticate the requesting
  deployment and verify its binding before processing a manifest. Test retries,
  interrupted runs, revocation, and customer recovery.
- Extend and review the runtime-role permission ceiling for the actual data
  plane. The sandbox rule covers the tested Authorization and wildcard actions;
  it does not classify all data, identity, or service-specific escalation paths.
  Repeat scope-change and protected-support probes under the final permissions.
- Integrate role creation, controller grant/removal, Terraform state, and
  automatic credential renewal into the real deployment workflow. Qualify the
  full AKS/data-plane lifecycle and confirm no hidden direct assignment path.
- Keep actual human Observer/Diagnostics profiles and the two-hour activation
  limit in their separate qualification stage.

Azure references: [role-definition permissions](https://learn.microsoft.com/en-us/azure/role-based-access-control/role-definitions), [assignment condition attributes](https://learn.microsoft.com/en-us/azure/role-based-access-control/conditions-authorization-actions-attributes), [Azure Policy array rules](https://learn.microsoft.com/en-us/azure/governance/policy/how-to/author-policies-for-arrays), and [Policy alias mechanics](https://learn.microsoft.com/en-us/azure/governance/policy/concepts/definition-structure-alias).
