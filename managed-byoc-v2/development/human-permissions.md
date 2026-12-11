# Human permission review and bootstrap wiring

[Maintainer records](README.md) · [Customer permission guide](../permissions.md#human-profiles)

## Current status, December 11, 2026

The [routine Observer pass](observer-routine.md) created/read back all five
definitions after correcting the rejected log action to workspace table-query
permissions. Group-only ARM/AKS reads and expected denials passed, and all test
access/resources were removed. The live record supersedes the role-creation and
log-action assumptions in the earlier checkpoints below. Named human sign-in,
Diagnostics execution/log access and security escalation probes remain separate.

## Bootstrap wiring checkpoint, 9984c20

Bootstrap now consumes five canonical human JSON bodies under
`modules/byoc-bootstrap/permissions/roles/human/`. Independent opt-in
`enable_human_permissions=false` preserves the default resource configuration
and Deployment delegation condition. With the opt-in enabled, bootstrap creates
five definitions; optional `observer_groups` binds existing Entra groups to
both Observer components in all enrolled groups. Empty groups means definitions
only. Diagnostics has no assignment resource, principal input, activation
mechanism, or claimed expiry enforcement. No Azure apply has been run for this
implementation.

### Review findings and resolutions

| Finding | Resolution |
| --- | --- |
| Per-cluster Observer grants conflicted with bootstrap-first and future-cluster coverage | Bind the narrow metadata/metrics component at enrolled workload groups. AKS inherits it; no cluster inventory, Kubernetes provider, or assignment controller is needed. This intentionally covers every cluster in the enrolled group |
| New human roles were absent from Deployment's blocked-role list | Include all five deterministic IDs in both request/resource condition branches when the human package is enabled. Install the exclusions before creating the human definitions via an explicit permission-prerequisite dependency |
| Workload role-authoring could otherwise reach support definitions | Include the protected bootstrap group in every human definition's assignable scopes. Updating those definitions requires authority across all scopes; actual Observer assignments stay at enrolled workload groups |
| Ordinary Terraform assignments would make Diagnostics standing access | Create/export its definitions only. Leave named temporary assignments, scope selection, authorization and expiry to a separately qualified activation implementation |
| Observer inventory needed both public Resources operation names | Add `Microsoft.Resources/subscriptions/resources/read` alongside `Microsoft.Resources/resources/read`; grant both only at enrolled groups |
| GUID case/duplicate aliases could cause redundant bindings | Normalize assignment principal GUID case; validate stable labels, object-GUID syntax, duplicate values and the opt-in prerequisite. Use labels, not apply-time group IDs, in for_each keys |
| Broad workload writes/log access could be mistaken for narrow commands | Keep explicit customer caveats: Deployment/StatefulSet writes include creation/config/image/service-account changes; exec can use workload identities; collected logs can span all namespaces in a cluster |
| Incomplete service coverage | Keep node-pool writes, Managed Redis recovery, CRD wildcard access, workspace-wide logs, direct Secret/service-key/data/state access and IAM writes excluded. Live pod-log and async recovery-command coverage still need qualification |

Human role definitions remain assignable within the protected bootstrap and
enrolled groups; those are **availability scopes**, not human access grants.
Future Diagnostics activation must enforce the narrower resource/namespace/log
scopes described in the customer map. Reusing approved Observer groups in each
regional bootstrap supplies cross-region coverage without a subscription grant.
New workload groups still require customer bootstrap enrollment.

The accepted native Azure transitive IAM limit is unchanged. Named-role
exclusions and protected definitions do not prove that an equivalent workload
grant cannot be created. The prior Deployment-only security pass did not test
these new human definitions, group grants, or changed direct-assignment list.

### Local qualification

The required Terraform 1.17.2 script checks formatting, init with backend disabled,
and validation for bootstrap plus both examples, then runs mocked plans and
executor unit checks. New mocked-plan cases cover disabled/default behavior,
definitions without assignments, preservation of all JSON arrays, protected
definition scopes, both condition branches' human-role exclusions, two Observer
groups across managed/existing workload groups, GUID normalization, and invalid
inputs. These mocks do not authenticate to Azure or prove effective access.

The first run caught two assertion-only issues: Terraform's typed empty sets
needed normalized comparison, and computed role resource IDs needed distinct
plan-time mock overrides. The source wiring itself passed validation.

Final local verification passed:

- Formatting/init/validation for all three Terraform roots with Terraform
  1.17.2 and the existing AzureRM 5.16.0 locks.
- 15 bootstrap mocked-plan cases, two runtime-fixture mocked-plan cases, and
  five executor unit tests. The final bootstrap-only run adds a semantic guard
  for Observer reads/topology/metrics and the absence of direct IAM, RBAC,
  Secret, key-listing and administrator-credential permissions.
- Five strict JSON bodies with 67 permission entries: 66 match the public
  operation catalogs/classification; the table-specific log action is supported
  by Microsoft's documented template rather than an enumerated catalog entry.
- Permission-delta comparison against `a014e15`: only the additional inventory
  read changed; the other role contents are preserved while moving to canonical
  consumed paths.
- Local Markdown file/anchor/code-fence checks and `git diff --check`.

No live plans, Azure applies, real role assignments, authorization probes, or
federation/activation changes were performed. Local mock success does not close
the qualification items below.

### Deferred qualification

- Live custom-role creation, including the documented legacy table-specific log
  action; effective permissions at inherited RG and namespace scopes; inherited
  Azure/native Kubernetes grants and private connectivity.
- Representative read/health/metric, pod-log, exec and recovery commands,
  including asynchronous operation polling and the integrated `v2` baseline.
- Additional scope/transitive security checks affected by the new role catalog
  and direct-assignment exclusions. Stop and check the requested Daybreak mode
  before starting security probes.
- Workforce federation/provisioning, individually authorized Diagnostics
  activation, two-hour request policy, actual grant/token/session cutoffs and
  licensing/removal recovery. No cloud changes occurred in this pass.
- Retirement must close external active/eligible assignments before deleting
  definitions or removing their enrolled assignable scopes.

Sources: [Azure scope inheritance for AKS](https://learn.microsoft.com/en-us/azure/architecture/aws-professional/eks-to-aks/workload-identity),
[custom-role ownership and deletion prerequisites](https://learn.microsoft.com/en-us/azure/role-based-access-control/custom-roles#who-can-create-delete-update-or-view-a-custom-role),
and the operation catalogs/log references in the initial checkpoint below.

## Initial draft checkpoint, a014e15

**December 11, 2026:** first-pass Observer and Diagnostics permissions are ready
for review. This is permission rationalization only, ahead of workforce sign-in
and activation work. No Azure roles/assignments, bootstrap inputs, Terraform
resources, Entra integration, PIM workflow, or cloud resources changed.

### Composition and permission decisions

The AWS baseline is `managed-byoc/policies/inspection-policy.json` plus
`inspection-services-policy.json`; Diagnostics retains both and adds
`diagnostics-policy.json`. The Azure drafts preserve that baseline-plus-additions
composition, separating components whose assignment scopes differ. The exact
files and intended scope map are in the customer guide, rather than a duplicate
per-action rationale spreadsheet.

| Decision | Reason and practical effect |
| --- | --- |
| Enumerated Observer management reads | Generic Reader/Monitoring Reader can include log data. Sensitive service settings and Front Door route/rule configuration are held for Diagnostics |
| Minimal cluster metadata for Observer | Pod/controller specifications, ConfigMaps, and event messages may expose environment values or customer content; Observer gets nodes, namespace names, and CPU/memory metrics |
| Resource-specific Diagnostics service assignments | PostgreSQL parameter writes and legacy Redis force reboot are operationally disruptive; other services in an enrolled group need not receive these grants |
| Namespace-scoped workload additions | Deployment/StatefulSet writes permit create/update, image/config/service-account changes; they are broader than scale/restart. Exec can use workload credentials. No independent namespace/data/IAM containment claim follows |
| Separate collected-log component | Resource-context ContainerLogV2 authorization has resource/table scope, not Kubernetes namespace scope. It can expose every namespace logged against an approved cluster |
| No broad node-pool or infrastructure writes | `agentPools/write` creates/configures pools as well as scaling. Full AKS/node lifecycle belongs to Deployment until separately reviewed |
| No direct Secret/RBAC/service-key grants or CRD wildcard | Avoid claiming a narrow support role while adding standard writer/admin bundles. Existing workload identities and admission rules still determine indirect reach |

Observer metadata can contain arbitrary names, annotations, tags, labels, and
metric dimensions. Its direct-grant restrictions are not proof of a data-blind
effective identity. Check inherited Azure grants and native Kubernetes bindings
when roles are eventually qualified.

### Static review and open qualification

The five JSON documents are permission bodies under
`modules/byoc-bootstrap/permissions/drafts/human/`, deliberately outside the
explicit filenames loaded by Terraform. JSON structure, duplicate entries,
action/DataAction classification against Microsoft's public operation catalogs,
and local documentation links are checked without creating roles or calling
Azure authorization APIs. The table-specific log action is the documented
resource-context template substitution, not an enumerated provider-catalog
entry. These checks do not prove role creation, command coverage, or allow/deny
behavior.

Static checks passed for all five JSON bodies: 66 permission entries, of which
65 match the public operation catalogs (case-insensitive), plus the explicitly
documented table-specific log permission. JSON duplicate keys/entries, array
structure, local Markdown link targets, code fences, and `git diff --check`
passed. All 14 changed files are JSON or Markdown. No Terraform validation,
plan/apply, role creation, live role tests, or security probes were run.

Before installation or operational use:

1. Review the operational envelope: full Deployment/StatefulSet writes,
   PostgreSQL parameter changes, legacy Redis reboot risk, and cluster-wide
   application-log visibility. Decide whether each belongs in the supported
   Diagnostics runbook.
2. Resolve desired node-pool scaling and Managed Redis recovery capabilities
   against the final `v2` service baseline. They are intentionally absent now;
   the legacy `Microsoft.Cache/redis/forceReboot/action` does not cover Managed
   Redis. Review Gateway/custom-resource requirements without granting every CRD.
3. Qualify isolated roles with a temporary test identity, separately from the
   full workforce integration. Validate resource listing/health/metrics,
   connection-config retrieval, Kubernetes discovery, namespace/cluster scopes,
   and representative recovery commands. Check AKS's pod-log subresource
   mapping; its public operations catalog has `pods/read` and `pods/exec/action`
   but no separate `pods/log/read` entry. Do not invent an unsupported action.
4. Qualify the proposed historical-log role's creation and resource-context
   query behavior with Analytics-plan ContainerLogV2, resource-permission access
   mode, and populated `_ResourceId`. Microsoft's table-specific Actions method
   is documented as legacy. Review the supported replacement before adopting
   it; do not silently substitute a workspace reader or preview ABAC control.
   Legacy ContainerLog, other backends, and audit tables are outside this draft.
5. After permission review, wire customer-owned definitions/assignments to
   enrolled resource and AKS scopes. Keep human permission bodies canonical and
   bootstrap state protected. Newly created clusters/namespaces require an
   explicit customer-owned assignment reconciliation design; an RG grant alone
   does not install the cluster/namespace rows. Do not introduce a custom runtime
   assignment controller.
6. Qualify individual Entra sign-in, activation/closure, two-hour request limits,
   licensing, and actual grant/token/session cutoffs separately. The JSON does
   not implement expiry or an independent approval boundary.

Live role tests, adversarial probes, and federation/activation implementation
were explicitly deferred for this pass. Stop and check the user's requested
Daybreak/Cybersecurity mode before initiating any security-testing phase. No
special mode was needed for these file edits and public-reference checks.

### References reviewed

- [AWS profile files](https://github.com/braintrustdata/terraform-aws-braintrust-data-plane/tree/main/managed-byoc/policies)
- [Azure custom-role permission bodies](https://learn.microsoft.com/en-us/azure/role-based-access-control/custom-roles)
- [AKS custom roles and namespace scopes](https://learn.microsoft.com/en-us/azure/aks/entra-id-authorization#create-custom-roles-definitions)
- [Container operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/containers), [database operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/databases), [Monitor operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/monitor)
- [Networking operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/networking), [storage operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/storage), [security operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/security), [management operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/management-and-governance)
- [Azure log resource permissions and access-mode prerequisites](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/manage-access#resource-permissions)
- [ContainerLogV2 resource association](https://learn.microsoft.com/en-us/azure/azure-monitor/reference/tables/containerlogv2)
- [Kubernetes Pod specification](https://kubernetes.io/docs/reference/kubernetes-api/workload-resources/pod-v1/)
