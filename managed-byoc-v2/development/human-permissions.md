# Human permission draft review

[Maintainer records](README.md) · [Customer permission guide](../permissions.md#human-profiles-review-drafts)

**December 11, 2026:** first-pass Observer and Diagnostics permissions are ready
for review. This is permission rationalization only, ahead of workforce sign-in
and activation work. No Azure roles/assignments, bootstrap inputs, Terraform
resources, Entra integration, PIM workflow, or cloud resources changed.

## Composition and permission decisions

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

## Static review and open qualification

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

## References reviewed

- [AWS profile files](https://github.com/braintrustdata/terraform-aws-braintrust-data-plane/tree/main/managed-byoc/policies)
- [Azure custom-role permission bodies](https://learn.microsoft.com/en-us/azure/role-based-access-control/custom-roles)
- [AKS custom roles and namespace scopes](https://learn.microsoft.com/en-us/azure/aks/entra-id-authorization#create-custom-roles-definitions)
- [Container operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/containers), [database operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/databases), [Monitor operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/monitor)
- [Networking operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/networking), [storage operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/storage), [security operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/security), [management operations](https://learn.microsoft.com/en-us/azure/role-based-access-control/permissions/management-and-governance)
- [Azure log resource permissions and access-mode prerequisites](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/manage-access#resource-permissions)
- [ContainerLogV2 resource association](https://learn.microsoft.com/en-us/azure/azure-monitor/reference/tables/containerlogv2)
- [Kubernetes Pod specification](https://kubernetes.io/docs/reference/kubernetes-api/workload-resources/pod-v1/)
