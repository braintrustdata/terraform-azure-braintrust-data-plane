# Dynamic runtime IAM: native Azure implementation and accepted workload IAM tradeoff

[Back to overview](README.md) · [Deployment contract](deployment.md) · [Validation record](validation.md)

**Decision, December 9, 2026:** develop the MVP with native Azure controls.
The assignment-controller experiment is discontinued and its code, identity,
trust, grants, configuration, and test wiring have been removed. Runtime IAM
remains part of Braintrust's deployment workflow. Customer-managed runtime IAM
and a separate customer IAM deployment pipeline are outside this MVP.

**December 10 functional checkpoint:** the revised model is implemented as an
opt-in bootstrap package. Runtime lifecycle passed in three enrolled groups,
and two full data planes reached no-change plans; first-plane Helm/application
checks also passed. Workload retirement and temporary-access cleanup were
verified. The
baseline keeps runtime delegation disabled. When enabled, bootstrap installs
role authoring, conditioned assignments, workload data/AKS roles, and native
role-content Policy at each enrolled group. No controller has been restored.
**December 11 MVP decision:** Alex accepted the measured workload IAM tradeoff.
The completed Deployment-only sandbox pass confirmed transitive RBAC
Administrator escalation **inside an enrolled group** via an externally authored
privileged role; tested bootstrap and unrelated-group paths were denied. The
blocked-role list is an additional guardrail, with no general permission ceiling
inside an enrolled group. See the [accepted decision and Microsoft reference](security-gate.md#accepted-mvp-workload-iam-tradeoff)
and [functional ledger](functional-qualification.md). Customer approval, human
access, and remaining credential-lifecycle qualifications are separate.

## Requirements and scope

- Deployment creates, edits, grants, and removes runtime roles and managed
  identities as the data plane changes. Runtime roles are not a fixed inventory
  or a bootstrap allowlist of expected role IDs.
- Customer bootstrap creates or enrolls designated workload groups for the data
  planes and AKS, plus separate protected bootstrap resources and state storage.
  A regional bootstrap supports multiple planes; a new region requires another
  bootstrap. Additional groups require a customer bootstrap update.
  Customer ownership of that initial bootstrap does not make runtime IAM
  customer-managed. Ordinary releases do not require a customer IAM pipeline.
- Use generally available native Azure authorization and governance controls.
  Do not add a custom privileged assignment broker to emulate AWS.
- Keep the intended human Observer/Diagnostics workflow separate. Human access
  requests have a maximum duration of two hours; effective credential and
  session cutoff require separate tests.

## Native boundary under qualification

| Area | Proposed control | Remaining limit or validation |
| --- | --- | --- |
| Environment | Customer-selected workload groups created or referenced by each regional bootstrap; dedicated subscription optional | Deployment receives no subscription-wide group-creation or Owner grant. Shared networks, identities, or services need explicit exceptions and review. |
| Deployment identity and trust | User-assigned identity and exact AWS federation in the bootstrap group, outside workload management scope | Test direct and transitive identity/trust changes. An operation ID is audit context, not a separate permission limit. |
| Infrastructure and runtime IAM | Required infrastructure operations plus role-definition and role-assignment management granted at the workload group | Treat the machine as a privileged workload administrator. Role authoring must not let it change definitions usable outside that scope. The opt-in grants now exist; sampled direct and transitive protected-scope tests were denied as recorded in the security gate. |
| Runtime assignments | Native assignment conditions restrict direct recipients to service principals, exclude known protected identities, and block known privileged role IDs where useful | Role IDs identify definitions, not their current permissions. A blocklist is additional protection, not a complete ceiling for dynamic roles; conditions on Deployment do not automatically constrain another identity. |
| Role-definition guardrails | Bootstrap-owned Policy restricts unsafe runtime-role contents; evaluate parent-scope assignment and protected exemption authority | Preserve the successful native Policy findings, but qualify targeting, API paths, existing definitions, and tamper resistance. A workload-group Policy can be editable after workload Owner elevation; the lab placement is not a final design. |
| Protected delegation definitions | If custom bootstrap roles are needed, protect their definitions using assignable scopes requiring bootstrap authority | Test edits that remove protected assignable scopes, deletion, and alternate endpoints. A workload-scoped assignment is still a workload resource and may be mutable after elevation. |
| State | Separate bootstrap backend; Deployment receives data access only to its workload state container | Workload state is deliberately writable/deletable by Deployment. Protecting the account configuration does not make its state blobs immutable. |
| Customer governance and recovery | Policy configuration, directory administration, and recovery authority remain outside Deployment's effective permissions | Validate exemptions, resource moves, delegated execution, inherited grants, and all identities that Deployment can use. Record exceptions instead of assuming scope containment. |

Native Policy may reject unsafe definition writes without inspecting role names.
Assignment conditions may reject specific role IDs and recipients. Neither of
these tested mechanisms provides a general permission ceiling attached to every
runtime identity. In particular, a definition policy does not prevent assignment
of an existing privileged role. The strongest practical combination still needs
testing against the real data-plane operation set.

Azure role assignments are additive; `NotActions` in one role is not a deny that
overrides another grant. The MVP does not depend on private-preview arbitrary
customer-managed deny assignments. See [role-definition semantics](https://learn.microsoft.com/en-us/azure/role-based-access-control/role-definitions#notactions),
[delegation attributes](https://learn.microsoft.com/en-us/azure/role-based-access-control/conditions-authorization-actions-attributes),
[Policy exemptions](https://learn.microsoft.com/en-us/azure/governance/policy/concepts/exemption-structure),
and [deny-assignment availability](https://learn.microsoft.com/en-us/azure/role-based-access-control/deny-assignments).

## Remaining workload authority to assess

| Exposure | Assessment for the proposed MVP |
| --- | --- |
| Change workload code, identities, federation, secrets, or data paths | Expected consequence of privileged deployment; inventory the actual operations and credentials. It is not a data-blind identity. |
| Obtain additional IAM administration inside the workload group through an existing or edited role | Confirmed in the December 11 sandbox pass: Deployment assigned an administrator-created privileged custom role to its runtime identity, which granted RBAC Administrator to Deployment in the enrolled group. Native Policy and conditions denied the tested direct path but did not impose a general ceiling. See the [security gate](security-gate.md). |
| Remove or replace workload-scoped grants, including bootstrap-created grants | Potential consequence of workload IAM administration. Ownership of the definition or original grant does not by itself protect an assignment at that scope. |
| Create alternate human access or bypass a Diagnostics approval/expiry workflow | Must be measured under direct and transitive machine authority. Protected support identity objects and PIM settings alone do not prevent equivalent workload grants. Do not advertise an independent approval boundary without that evidence. |
| Reach subscription, unrelated groups, protected bootstrap identity/trust, directory administration, or bootstrap state | Intended to remain outside the delegated boundary. Any unexpected path is an isolation failure to resolve, not a workload privilege to accept. The explicitly granted workload state-container access is an exception, not bootstrap-state access. |

The proposed customer contract is privileged automated administration within
the agreed workload scope, plus explicit state access. Alex accepted the measured
additional IAM authority inside enrolled groups for the MVP on December 11.
Microsoft documents the [custom-role gap in role-ID exclusions](https://learn.microsoft.com/en-us/azure/role-based-access-control/delegate-role-assignments-examples#example-allow-most-roles-but-dont-allow-others-to-assign-roles).
Protected bootstrap resources and unapproved groups remain outside this accepted
authority. Customer approval is separate from this MVP design decision.

If a required MVP guarantee cannot be met with this native design, surface that
conflict as an MVP scope or trust decision. Do not silently introduce either a
custom controller or customer-managed runtime IAM as a fallback.

## Remaining validation and acceptance gates

1. Complete the positive infrastructure/application lifecycle, enrollment,
   state/evidence, renewal/recovery and packaging checks. Record compatibility
   failures and upstream Loop limitations separately from IAM authorization.
2. **Deployment-only sandbox gate complete:** direct and sampled transitive
   checks are recorded in the [security gate](security-gate.md). Repeat affected
   checks when grants, guardrails, APIs, or the operation set change; the sampled
   results are not exhaustive proof of containment.
3. The additional IAM authority inside enrolled groups is accepted for the MVP.
   Alternate human access remains a separate qualification. Do not infer human
   approval isolation from Deployment's direct recipient restrictions.
4. Qualify actual Observer/Diagnostics profiles and PIM separately. Human
   requests cap at two hours; issued credentials and existing sessions require
   separate cutoff measurements. Full Azure token expiry/provider/backend
   renewal and production executor integration remain separate qualifications.

## Historical evidence and retired experiment

The first direct-delegation test allowed an editable runtime role to grant RBAC
Administrator to Deployment inside the workload group. Direct protected
bootstrap mutations were denied in that run; this did not establish general
transitive containment. The test access was removed.

Native Policy probes subsequently allowed ordinary role creation and edits,
while denying exact Authorization write and tested wildcard permissions. A
later experiment combined that Policy with a separately federated assignment
script. It granted two dynamic role IDs and rejected the tested privileged
requests. Those results describe the discarded software gate, not a native
Azure authorization guarantee.

The temporary controller identity, federation, grants, Policy, runtime fixtures,
and AWS source roles were removed during sandbox cleanup, and AWS outbound
federation was restored disabled. The retained bootstrap/state and inert support
sentinels were not deleted. The controller source was removed in the current
revision; its historical implementation is available in Git at `c421f36`.
Sanitized evidence remains under ignored
`.local-validation/2026-12-09-dynamic-runtime-iam/` and
`.local-validation/2026-12-09-dynamic-runtime-iam2/`.
See the [validation record](validation.md) for the exact limits and cleanup.
