# Deployment permission contract

[Back to overview](README.md#start-here)

**Status, December 11, 2026: functional and Deployment-only sandbox security passes complete; workload IAM tradeoff accepted for the MVP.**
The assignment-controller experiment is discontinued and removed. Bootstrap now
supports multiple customer-enrolled workload groups and an optional native
Deployment package for dynamic role authoring, conditioned role assignments,
workload data operations, and AKS administration. It remains disabled by default.
See the [functional qualification ledger](functional-qualification.md) and
[security gate](security-gate.md) for live results and remaining qualifications.

The MVP uses Azure's native scopes, RBAC conditions, Policy, and federation.
Braintrust's deployment workflow manages dynamic runtime IAM. Customer-managed
runtime IAM and a separate privileged customer IAM pipeline are outside the MVP.
The proposal accepts no AWS-style runtime permission-ceiling claim. See the
[native boundary and authority assessment](dynamic-runtime-iam.md).

## Ownership and resource scopes

| Owner | Resources and authority |
| --- | --- |
| Customer onboarding/bootstrap | Deployment identity and exact trust; initial grants and any protected delegation definitions; separate state account; workload resource group creation; agreed native governance |
| Data-plane Terraform through Deployment | Workload infrastructure, runtime managed identities/federation, custom roles, and scoped runtime assignments as releases change |
| Customer directory administrators | Workforce/B2B integration, groups, external-access policy, and directory consent |
| Support bootstrap, future implementation | Observer, Diagnostics, Support Activation, and the selected PIM/RBAC access workflow |

Each regional bootstrap creates a protected `bt-<binding>-bootstrap` group and
creates or references customer-selected workload groups through the
`workload_resource_groups` map. Each data plane uses one enrolled group and a
separate state/evidence container pair. Adding another group requires a customer
bootstrap update; Deployment has no subscription-wide group-creation grant.
A dedicated subscription is optional. Other co-located resources are outside
the intended delegation; sampled direct and transitive tests denied access there.

Deployment identity/trust, protected definitions and storage configuration sit
in the bootstrap group. Deployment deliberately has container-scoped workload
state and evidence access there; bootstrap's own state uses another backend
outside those grants. Shared Deployment authority spans all enrolled groups,
so these groups are not isolated from that shared identity.

The data-plane example passes the selected group's name through
`existing_resource_group_name` and runs with Entra AKS authentication, Azure
Kubernetes RBAC, and local accounts disabled. See the
[Deployment example](../examples/byoc-deployment/README.md).

Runtime roles are module-managed and can change in number, IDs, and permissions.
Bootstrap must not enumerate an expected runtime role inventory. Customer
ownership of onboarding/governance is distinct from managing runtime IAM for
each release. Changes to the agreed outer permission boundary still require
review; ordinary runtime changes inside it use Braintrust's workflow.

```mermaid
flowchart TB
    C[Customer bootstrap administrator] --> B[Separate bootstrap Terraform state]
    C --> P[Protected bootstrap group<br/>Deployment identity, trust, state account]
    C --> G[Reviewed native workload grants and governance]
    C --> W[Workload group created during onboarding]
    A[Dedicated AWS deployment role] -->|exact issuer, subject, audience| E[Entra token service]
    P -.->|federation configuration| E
    E -->|Azure token| D[Deployment executor]
    G -.-> D
    D -->|infrastructure and dynamic runtime IAM| W
    D -->|container-scoped state access| S[(Workload state)]
    P --- S
```

## Installed baseline and opt-in native grants

| Block | Implementation | Limits and qualification |
| --- | --- | --- |
| Authentication | Exact AWS issuer/source role and Entra exchange audience on Deployment UAMI | Wrong source/audience denials were measured. Wrong issuer, full token expiry, and automatic renewal remain open. Federation does not supply private network connectivity. |
| Infrastructure | Contributor at each enrolled workload group | Inventory required service operations and native restrictions with the real module. This is privileged access that can expose workload data or credentials. |
| State | Blob Data Contributor at each workload state container; separate evidence-write grant; shared keys disabled | Keep bootstrap state separate. Public endpoint, writable/deletable workload state, retention/recovery, and private connectivity need explicit qualification. |
| Runtime role authoring | Opt-in role-definition management at enrolled groups, with bootstrap-owned role-content Policy | Workload-scoped role-definition management with independently protected native Policy where useful. Protect bootstrap definitions and test all usable definition endpoints. |
| Runtime role assignments | Opt-in native Terraform assignments; no separate assignment identity or controller manifest | Deployment uses native Terraform assignments. Conditions can restrict direct recipients and known privileged role IDs, but cannot enforce the referenced role's permission contents. No fixed runtime-role allowlist. |
| Governance | Opt-in bootstrap-owned Policy assigned at enrolled workload groups | Qualify Policy ownership/assignment/exemptions outside effective workload administration. Do not assume a workload-group assignment survives Owner elevation there. |
| AKS, Helm, Loop, service secrets and keys | Functional qualification in progress; Loop remains disabled/unqualified | Inventory actual native and Kubernetes operations, identities, data access, network paths, and any cross-group exception before full deployment. |

## Workload authority and the Azure limitation

The earlier test showed that Deployment could edit an allowed runtime role and
use its identity to grant RBAC Administrator back to Deployment in the workload
group. Native Policy later blocked the tested unsafe edits, but role-assignment
conditions check role IDs and recipients rather than permission contents. An
existing privileged custom role enabled the confirmed transitive grant in the
December 11 sandbox pass. `NotActions` is not a deny overriding other grants.
See [delegation attributes](https://learn.microsoft.com/en-us/azure/role-based-access-control/conditions-authorization-actions-attributes)
and [role-definition semantics](https://learn.microsoft.com/en-us/azure/role-based-access-control/role-definitions#notactions).

The MVP treats Deployment as a privileged workload administrator. On December
11, 2026, Alex accepted the measured additional IAM authority inside enrolled
groups. Microsoft documents the [custom-role gap in blocked-role conditions](https://learn.microsoft.com/en-us/azure/role-based-access-control/delegate-role-assignments-examples#example-allow-most-roles-but-dont-allow-others-to-assign-roles):
excluding known role IDs does not reject another role with equivalent IAM
permissions. The tested path required an administrator-created privileged custom
role assignable within the group; Deployment's own unsafe role edit was denied.

Subscription administration, directory administration, unrelated groups,
protected bootstrap identity/trust, and bootstrap state remain outside the
intended delegation. The [Deployment security gate](security-gate.md) records the
tested direct and transitive denials and the limits of that evidence. The
accepted tradeoff provides no general IAM ceiling inside an enrolled group.

Bootstrap-owned role definitions and identity objects must not be confused with
assignments at the workload group. Elevated workload authority may remove or
replace workload-scoped grants, including grants created during bootstrap. It
could also create equivalent human access outside the intended Diagnostics
workflow. Separate support identity objects and PIM settings do not by
themselves prove an independent approval or expiry boundary. Human requests
still cap at two hours; credential/session cutoff is a separate qualification.

The [authority assessment](dynamic-runtime-iam.md#remaining-workload-authority-to-assess)
records the tradeoffs and next gates. A conflict with a required MVP guarantee
must be raised explicitly; neither a custom controller nor customer-managed
runtime IAM is an implicit fallback.

## Functional and security qualification

Use the [baseline example](../examples/byoc-bootstrap/README.md) and
[native runtime fixture](../examples/byoc-runtime-iam-fixture/README.md).
The fixture requires `enable_deployment_permissions = true`. Normal dynamic-role
creation and a harmless edit have passed in the functional sandbox. These are
positive lifecycle checks, not evidence of denied escalation or scope escape.
Inert support sentinels are test targets, not actual human profiles. The
Deployment-only adversarial pass is complete; see the [results](security-gate.md).
The table below describes required evidence across qualification stages. Human
profiles and remaining credential-lifecycle checks need separate qualification.

| Probe | Required evidence |
| --- | --- |
| Federation and caller | Expected Deployment exchanges and operates; wrong issuer/subject/audience rejected. Admin applies do not prove Deployment permissions. |
| Dynamic runtime lifecycle | Deployment creates/edits/grants/removes a new role ID without a bootstrap inventory update; native Terraform converges with bounded read-only retries. |
| Definition/grant/Policy mutation | Record direct and transitive privileges, including changed assignable scopes, existing custom/built-in roles, policy exemptions, and removal of conditions. Workload privileges are assessed explicitly. |
| Scope containment | Subscription/unrelated-group grants and protected bootstrap identity/trust/definition mutations denied. Test runtime identities, federation, inherited access, and delegated execution. |
| Human/support implications | Test alternate grants and standing access through the strongest workload identity. Do not infer approval isolation from direct Deployment denials. |
| State and recovery | Backend/lease operations work; bootstrap state is inaccessible. Measure interrupted operations, renewal, revocation, and cleanup. |

Record valid requests, caller, scope, API version, HTTP result/error, request IDs,
timestamps, and cleanup in an append-only journal. A 400/404 or network failure
does not establish authorization denial. Preserve unexpected access and retire
test grants/trust with bootstrap authority. Mock tests verify configuration only.

## Module compatibility and follow-on work

The runnable bootstrap pins Terraform **1.17.2** and AzureRM **5.16.0**. The
separate Deployment example pins Terraform **1.17.2**, AzureRM **4.81.0**,
Random **3.9.1**, AzAPI **2.14.0**, and HTTP **3.6.3**. Reviewed locks are included.
Provider registration and regional quota remain customer/bootstrap prerequisites;
Deployment does not silently register subscription providers. Await provider
registration completion before launching workload Terraform.

The functional integration includes AKS authentication controls at `0560eb2`,
[Terraform Loop #42](https://github.com/braintrustdata/terraform-azure-braintrust-data-plane/pull/42)
at `48ed5fef8097b9f85a0542b40dfb2d3df340126b`, and an isolated Helm integration
of main `0edb0dcb461f91b61d9bf2fccf89f17afcced7db` with
[Helm Loop #144](https://github.com/braintrustdata/helm/pull/144) at
`b90ba4a550492da3e722dac7d7c929df2f9f1d28`. These are local integration inputs,
not an upstream merge or release. The Loop installer still has an unfinished
image pin, so live Loop is disabled. Its local tests do not establish runtime
readiness. Record Loop as an outstanding capability rather than broadening
Deployment or human permissions around an unfinished dependency.

AKS creates its own node resource group. Its associated lifecycle through the
AKS service is part of cluster administration, while Deployment's direct grants
remain on enrolled workload groups. Do not confuse that service-managed group
with permission to create/manage arbitrary sibling groups. Include this path
explicitly in the later containment qualification.

The existing data-plane module still uses legacy Azure Cache for Redis. A
successful run in this existing sandbox does not qualify availability to new
Azure customers; track the Managed Redis transition separately. Ingress,
private connectivity, production sizing, and application/Loop integration can
also change the required operation set.

## Checkpoint status

| Area | Status |
| --- | --- |
| MVP direction | Native Azure implementation under qualification; dynamic runtime IAM; no custom controller or customer-managed runtime IAM |
| Code | Multi-group bootstrap, opt-in native delegation/Policy/data grants, independent state/evidence, and a renewable local executor |
| Historical live evidence | Original delegation failed escalation acceptance; discarded-controller denials do not qualify the current package |
| Native workload authority | Functional lifecycle passed in three groups; Deployment-only sandbox gate complete; measured workload IAM tradeoff accepted for the MVP, with sampled protected-scope denials |
| Credential lifecycle | Live AWS assertion refresh and interrupted Terraform recovery passed; full Azure-token/provider/backend renewal and production adapter remain open |
| Full substrate/AKS, Helm, Loop | Two full planes and no-change plans passed; AKS user access and first-plane Helm install/upgrade/application readback passed; retirement and access cleanup verified; Loop disabled/unqualified |
| Observer, Diagnostics, PIM, workforce integration | Architecture only; request cap two hours; effective expiry and alternate-grant protection unqualified |
