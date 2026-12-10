# Deployment permission contract

[Back to overview](README.md#start-here)

**Status: experimental design preview.** Azure bootstrap, AWS-to-Entra
authentication, workload state, and the small runtime-IAM lifecycle passed in an
isolated sandbox on December 9. The initial direct-delegation mode failed a
transitive escalation test and has been removed. A later split-authority sandbox
run denied the tested escalation paths, while customer qualification remains open. Credential and recovery tests are recorded in
the validation record, with full Azure-token expiry and automatic renewal open.
This is not a supported customer bootstrap or a validated AKS deployment profile. See the [validation record](validation.md).

The initial goal is to establish ownership, identities, and scopes before
tightening service operations. Broad infrastructure grants are provisional.
See [Braintrust BYOC](https://docs.braintrust.dev/admin/deployment/byoc) for the
operating model and shared responsibilities.

## Ownership and resource scopes

| Owner | Resources and authority |
| --- | --- |
| Customer bootstrap | Deployment identity, exact federation trust, its role assignments, protected delegation definitions, state account configuration, and workload resource group creation |
| Data-plane Terraform through Deployment | Workload infrastructure, runtime managed identities, workload federation, runtime custom roles, and scoped runtime assignments |
| Customer directory administrators | Workforce/B2B integration, groups, external-access policy, and directory consent |
| Customer support bootstrap, future implementation | Observer, Diagnostics, Support Activation, and the selected PIM/RBAC access controls |

The module creates separate `bt-<binding>-bootstrap` and
`bt-<binding>-workload` resource groups. Deployment has infrastructure write
authority only in the workload group, plus explicit state-container data access.
Its managed identity and federation credential live in the bootstrap group.
The bootstrap uses its own customer-controlled Terraform backend. Deployment's
state container must never hold bootstrap state.

Runtime IAM stays module-managed, including runtime custom-role definitions.
The external-dns DNS-reader role is an example. We do not move runtime IAM into
bootstrap as the default response to Azure authorization complexity.

```mermaid
flowchart TB
    C[Customer bootstrap administrator] --> B[Separate bootstrap Terraform state]
    C --> P[Protected bootstrap group<br/>Deployment identity, trust, state account]
    C --> G[Initial workload grants]
    A[Dedicated AWS deployment role] -->|exact issuer, subject, audience| E[Entra token service]
    P -.->|federation configuration| E
    E -->|short-lived token| D[Deployment executor]
    G -.-> D
    D --> W[Workload group<br/>infrastructure and runtime IAM]
    D -->|container-scoped state access| S[(Deployment state)]
    P --- S
```

## Initial permission blocks

| Block | Initial implementation | Limits and unfinished work |
| --- | --- | --- |
| Authentication | Customer-owned managed identity; exact AWS outbound issuer and dedicated IAM role subject; `api://AzureADTokenExchange` audience | AWS token smoke and direct Entra exchange passed December 9; wrong source role and audience were rejected. Automatic executor renewal and wrong-issuer coverage remain open; expired assertions and trust/grant removal were tested in the sandbox |
| Infrastructure | Built-in Contributor on the workload resource group | Broad starting point; no subscription-wide Contributor/Owner, resource-provider registration, or management rights on bootstrap resources |
| State | Storage Blob Data Contributor on one protected state container; shared keys disabled | OIDC backend read/write, native lease collision/release, and cross-container isolation passed. Grants permit blob writes/deletes; interrupted-run recovery passed, while blob-version restore and private connectivity remain open |
| Runtime role authoring | Separate custom role with role-definition read/write/delete; workload-scoped assignment | In split-authority sandbox mode, a workload-group Policy denied tested Authorization and wildcard role actions. It is not a complete privilege ceiling |
| Runtime grants, failed historical mode | Deployment had an assignment-manager grant with a fixed role-GUID allowlist | This failed transitive escalation acceptance and was removed from the current preview code |
| Runtime grants, split-authority sandbox mode | A separately federated protected controller identity has assignment authority and validates each dynamic role, recipient, and policy before a grant | The CLI mechanism passed the tested sandbox paths. Hosting, independent executor isolation, authenticated request admission, audit, and recovery are not implemented |
| Secrets and application deployment | Not granted by this first fixture | Inventory provider secret/key operations, service-specific data permissions, AKS authentication and Kubernetes authorization before substrate/Helm deployment |

The JSON under [bootstrap roles](../modules/byoc-bootstrap/roles/) is the source
for custom-role permissions; Terraform supplies scope and assignment wiring.
It is a module input format, not an independently installable Azure CLI role
document. Built-in roles are referenced by GUID. There are no duplicate custom
permission lists maintained in Terraform.

Protected delegation definitions include both bootstrap and workload groups in
`AssignableScopes`; their assignments to Deployment are workload-scoped. Microsoft
requires role-definition write permission across the assignable scopes. This is
a candidate protection, not a passed authorization test. In particular, test an
update that removes the protected assignable scope, not just an unchanged PUT.
See [custom-role administration](https://learn.microsoft.com/en-us/azure/role-based-access-control/custom-roles#who-can-create-delete-update-or-view-a-custom-role).

## Runtime-IAM escalation failed acceptance

The previous direct-assignment opt-in and fixed role-ID list were removed after
this failure. The current `enable_dynamic_runtime_iam` flag defaults to `false`
and is sandbox-only; it is not a customer-approved security boundary.

An allowlisted custom role GUID retained its identity while Deployment changed
its permissions at the workload-scoped role-definition endpoint. The assigned
caller-controlled runtime identity then created an unapproved RBAC administrator
grant for Deployment within the workload group. This is a demonstrated alternate
authorization path in the sandbox. Blocking Deployment's own principal directly
did not close that path. Protected bootstrap scope still denied the tested
write, but the workload delegation failed acceptance.

Do not declare self-protection complete based on role names, tags, `NotActions`,
or the ABAC condition alone. `NotActions` does not override a grant from another
assignment. No AWS-style permissions-boundary or SCP equivalence is claimed.
See [assignment delegation](https://learn.microsoft.com/en-us/azure/role-based-access-control/delegate-role-assignments-overview)
and [role-definition semantics](https://learn.microsoft.com/en-us/azure/role-based-access-control/role-definitions).

The next design must constrain role-definition contents independently of the
Deployment principal, or remove its ability to edit role definitions that it can
assign to a caller-controlled identity. Keep runtime IAM declared with the
workload module, but do not grant raw authoring and assignment authority together
in a customer bootstrap. A December 9 sandbox probe showed that Azure Policy
can reject the tested unsafe role-definition permissions without relying on the
role name, while allowing ordinary role edits. Assignment conditions and Policy cannot inspect
the referenced definition when a new assignment is requested, so the native
controls tested do not provide a dynamic assignment gate. A separately
protected assignment controller was implemented as a sandbox-only CLI and
tested with a separate federated identity. See the
[dynamic IAM record](dynamic-runtime-iam.md) for evidence and remaining
acceptance criteria. No hosted or customer-approved controller exists.

## Sandbox proof and acceptance

Use the [bootstrap example](../examples/byoc-bootstrap/README.md) and the
separately authenticated [runtime-IAM fixture](../examples/byoc-runtime-iam-fixture/README.md).
Optional Observer/Diagnostics/Support Activation sentinels provide protected
targets only; they are not the actual support permissions or human access flow.

| Probe | Acceptance requirement |
| --- | --- |
| Exact AWS source and a different source role | Approved identity exchanges successfully; wrong issuer/subject/audience fails |
| Runtime IAM create, read, update, remove | Deployment completes the fixture lifecycle under its own identity |
| Deployment identity/trust modification | Denied, including through a caller-controlled runtime identity |
| Protected role-definition update/delete | Denied; include changing/removing protected assignable scopes |
| Deployment assignment update/delete or new self-grant | Denied; include attempted removal of the assignment condition |
| Protected support sentinel definition/grant modification | Denied; include new grants to protected principals and to human principals |
| Subscription or unrelated resource-group grant | Denied |
| Role-content escalation | An edited runtime role must not permit bypassing protected IAM controls; record any additional workload-scope authority separately |
| State use and separation | Workload state/lease works; bootstrap state is absent and inaccessible |

Positive Terraform applies must run as Deployment. The fixture checks its caller
object ID so a bootstrap-admin apply cannot be counted as proof. A 400, 404,
network failure, or invalid payload is not authorization-denial evidence. Record
valid request bodies, caller, scope, API version, HTTP status, Azure request IDs,
timestamps, and cleanup. Compare a proposed negative request against an inert
admin-owned fixture to establish that the operation itself is valid. Stop and
have the bootstrap administrator inspect/recover after an unexpected success.

Local mock tests check configuration invariants and invalid-input handling only.
No Azure denial, token exchange, state round trip, or resource lifecycle is proven
by a successful local test. Production/custom-role delegation remains unaccepted
until the escalation and protected-role gates pass.

## Module compatibility and follow-on work

The standalone bootstrap targets Terraform **1.17.2** and AzureRM **5.16.0**
(verified December 9, 2026), with provider locks in its runnable examples.
The data-plane module/toolchain upgrade is a separate compatibility task.

Baseline source: `c4a7ad2fe98b17eb2c7ec5960c3046b5460e4e98`. This bootstrap has
not been qualified against a full module apply. Pin Terraform/provider/module
versions and one sandbox configuration before that step. Provider registration,
quota, service permissions, Key Vault access, and network access need review.

Account for Managed Redis and reusable AKS authentication controls as the
substrate catches up. Workload federation names, ingress, storage/availability
settings, and application integration can change the required operation set.
Track these changes by capability rather than expanding all profiles together.

[Terraform #42](https://github.com/braintrustdata/terraform-azure-braintrust-data-plane/pull/42)
and [Helm #144](https://github.com/braintrustdata/helm/pull/144) are WIP Loop inputs.
Reviewed heads: `f9dc76fdd5597ededb55442f664e4fffd0af5944` and
`e5b5aef5f3972c8907df148c2671142aef4a56c5`, respectively. Neither is merged or
live-qualified in this preview. They add a private sandbox AKS cluster, in-VNet
installer, workload/node/DNS/encryption identities, checkpoint storage, keys,
TLS secrets, and role definitions/assignments. The installer is another privileged
runtime identity. Its rights are not copied wholesale to Deployment or humans.
Loop is required for the complete Azure MVP, although the first substrate proof
can precede it. Its sandbox identity, data, retention, and support boundaries need
separate acceptance.

## Checkpoint status

| Area | Status |
| --- | --- |
| Architecture and ownership | Working contract; customer review invited |
| Deployment bootstrap and fixture | Experimental implementation; isolated Azure bootstrap and runtime create/update/refresh/no-change/removal passed December 9 |
| Configuration validation | Formatting/schema checks and 9 mock tests passed with Terraform 1.17.2 / AzureRM 5.16.0; no Azure evidence is implied |
| AWS outbound token smoke | RS256 signature, exact issuer/role/audience, and wrong-audience/algorithm/lifetime denials passed December 9; temporary role removed and original disabled account setting restored |
| Azure authentication, state, runtime lifecycle | Chunks 3–6 passed within the [recorded scope](validation.md); runtime fixture and experimental delegation removed, temporary AWS roles deleted and federation restored disabled |
| Protected IAM and credential lifecycle | Legacy direct runtime delegation failed chunk 7. The split-authority sandbox run denied the tested direct/transitive RBAC escalation paths and exercised dynamic grants through a separate controller, but production isolation and broader permission ceilings are open. Chunk 8 measured assertion renewal/expiry, trust and grant removal, and interrupted-run recovery; full Azure-token expiry and automatic renewal remain open |
| Full substrate/AKS, Helm, Loop | Not run |
| Observer, Diagnostics, PIM, workforce integration | Architecture only; no implemented customer profiles |
