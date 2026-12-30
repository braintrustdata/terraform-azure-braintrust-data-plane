# Permission reference

[Back to overview](README.md#start-here) · [Deployment ownership](deployment.md)

Review the assignment map together with the custom permission files, built-in
role definitions, and conditions below. The customer-applied Terraform bootstrap
consumes the permission files directly and supplies customer-specific identity
and scope values. Customers do not maintain a separate copy of those documents.
The [human profiles](#human-profiles) combine standing Observer access and
incident-based Diagnostics. Review the separate
[directory permissions](directory-integration.md#directory-permissions) for
sign-in consent, catalog administration and native PIM.

## Deployment assignment map

The regional bootstrap installs all of these standing grants together for the
Deployment managed identity. Review them alongside the assignment conditions
and role-content Policy below.

| Area | Role definition | Assignment scope | Assignment condition |
| --- | --- | --- | --- |
| Infrastructure | [Contributor](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/privileged#contributor) | Every enrolled workload group | None |
| Workload state | [Storage Blob Data Contributor](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/storage#storage-blob-data-contributor) | Each designated workload state container | None |
| Operation records | [Custom record writer](../modules/byoc-bootstrap/permissions/roles/operation-record-writer.json) | Each designated operation-record container | None |
| Runtime role authoring | [Custom role author](../modules/byoc-bootstrap/permissions/roles/deployment-author.json) | Every enrolled workload group | None. The role-content Policy below applies to role writes. |
| Runtime assignments | [Custom assignment manager](../modules/byoc-bootstrap/permissions/roles/deployment-assignments.json) | Every enrolled workload group | [Recipient and role restrictions](#assignment-conditions) |
| Workload Blob data | [Storage Blob Data Contributor](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/storage#storage-blob-data-contributor) | Every enrolled workload group | None |
| Workload keys | [Key Vault Crypto Officer](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/security#key-vault-crypto-officer) | Every enrolled workload group | None |
| Workload secrets | [Key Vault Secrets Officer](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/security#key-vault-secrets-officer) | Every enrolled workload group | None |
| Kubernetes administration | [AKS RBAC Cluster Admin](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/containers#azure-kubernetes-service-rbac-cluster-admin) | Every enrolled workload group | None |

Contributor and the workload data roles provide broad access within enrolled
groups. Role exclusions in one grant do not cancel another grant. The assignment
map describes this bootstrap's direct grants; inherited access and other
identities can change effective authority.

## Custom role files

| Source | Permission content |
| --- | --- |
| [deployment-author.json](../modules/byoc-bootstrap/permissions/roles/deployment-author.json) | Read, create/update, and delete role definitions |
| [deployment-assignments.json](../modules/byoc-bootstrap/permissions/roles/deployment-assignments.json) | Read role definitions and read, create/update, and delete role assignments |
| [operation-record-writer.json](../modules/byoc-bootstrap/permissions/roles/operation-record-writer.json) | Read designated container metadata and write/add Blob content; no direct Blob read/delete grant |

These are Azure role-definition permission bodies. Terraform fills in names,
descriptions, IDs, and assignable scopes. The files are not complete standalone
role-creation requests. All four action/exclusion arrays are consumed by the
bootstrap. Empty exclusion arrays add no restrictions, and exclusions are not
explicit denies against other grants.

Deployment role-authoring and assignment-management definitions include the
protected bootstrap group and enrolled workload groups in their assignable
scopes. The record-writer definition is assignable within the bootstrap group.
**Assignable scope is not an access grant.** Actual assignments are limited to
the groups and containers in the map above.

## Microsoft built-in roles

The bootstrap references these role IDs. Microsoft maintains their permission
contents; the repository does not publish independently maintained JSON copies.
The linked Microsoft definitions are the permission reference for these grants.

| Role | Built-in role ID |
| --- | --- |
| [Contributor](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/privileged#contributor) | `b24988ac-6180-42a0-ab88-20f7382dd24c` |
| [Storage Blob Data Contributor](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/storage#storage-blob-data-contributor) | `ba92f5b4-2d11-453d-a403-e96b0029c9fe` |
| [Key Vault Crypto Officer](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/security#key-vault-crypto-officer) | `14b46e9e-c2b7-41b4-b07b-48a6ebf60603` |
| [Key Vault Secrets Officer](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/security#key-vault-secrets-officer) | `b86a8fe4-44ce-4948-aee5-eccb2c155cd7` |
| [AKS RBAC Cluster Admin](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/containers#azure-kubernetes-service-rbac-cluster-admin) | `b1ff04bb-8a4e-4dc4-8eb5-8693973ce19b` |

## Assignment conditions

The [condition template](../modules/byoc-bootstrap/permissions/conditions/runtime-assignments.tftpl)
applies to Deployment's runtime assignment-management grant. It restricts direct
assignment creation/update and deletion to service-principal recipients and
excludes the following recipients and roles.

- Deployment itself and the customer-supplied `protected_principal_ids`, even
  when human access is disabled. The [regional example](../examples/byoc-bootstrap/README.md#regional-inputs)
  adds the assignment, enrollment and callback service principals from
  [`regional_support`](../modules/byoc-directory-integration/README.md#outputs-and-maintenance).
  Keep retained principals in the explicit list when changing or removing
  support, including any earlier scheduling application still present.
- Owner, User Access Administrator, and Role Based Access Control Administrator.
- This bootstrap's custom role-authoring, assignment-management, and record-writer
  roles, plus all five human roles when the human package is enabled.

The same recipient and role restrictions are checked against the request when
creating/updating a grant and the existing assignment when deleting it.
Terraform supplies the GUIDs and condition version. Review the planned scopes
and verify the resolved condition on the Azure assignment after deployment.

Deployment may still acquire additional IAM authority through workload
identities inside enrolled groups. These conditions only constrain its direct
assignments. See the [workload IAM limits and Microsoft reference](dynamic-runtime-iam.md#workload-iam-limits).

## Role-content Policy

The [runtime-role-content rule](../modules/byoc-bootstrap/permissions/guardrails/runtime-role-content.json)
applies to every enrolled workload group. It denies role-definition writes
whose actions or data actions match
`Microsoft.Authorization/*` or contain a wildcard in the provider namespace.
Provider-specific wildcards remain possible.

This rule checks definition writes, not the permission contents of an existing
role during assignment. It is an additional safeguard, not a general ceiling
on every identity or grant inside a workload group.

## Human profiles

Observer is standing read access for enrolled engineers. Only Diagnostics
requires incident authorization and PIM activation. The preview example
starts with human grants disabled so customers can review the definitions
before assigning access. The [regional configuration](../examples/byoc-bootstrap/README.md#directory-managed-support)
binds Azure inspection across enrolled resource groups. Kubernetes inspection
and Diagnostics require explicit targets. End-to-end workload access remains under review.

The capability map assumes both Observer and Diagnostics for a responder.
Observer supplies the standing baseline through a separate group.
Activating Diagnostics alone does not grant Observer permissions.
See [directory enrollment](directory-integration.md#enrollment-and-removal)
and the [bootstrap options](../modules/byoc-bootstrap/README.md#human-permissions-preview).

### Capability map

| Capability | Observer | Diagnostics, including Observer |
| --- | --- | --- |
| Azure inventory, selected platform properties, health, and metrics | In enrolled workload groups | Same |
| Kubernetes node/namespace metadata and CPU/memory metrics | Explicitly selected AKS clusters | Same |
| Pod/controller specifications, ConfigMaps, events, and service routing | No | Read in approved namespaces; can contain sensitive configuration |
| Application recovery | No | Delete pods; create/update Deployments and StatefulSets in approved namespaces |
| Interactive workload sessions | No | Pod exec in approved namespaces |
| Front Door | Profile and endpoint metadata | Also read routes, origin groups, origins, rule sets and rules on approved profiles |
| PostgreSQL recovery | No | Restart and read/update server parameters on approved servers |
| Redis service settings | No | Read legacy Redis and Azure Managed Redis settings |
| Redis recovery | No | Legacy Redis force reboot only; can cause data loss |
| Historical application logs | No | `ContainerLogV2` table queries in an approved dedicated Log Analytics workspace; effective access remains unqualified |
| Direct Secret, Key Vault secret/key, Blob content, or deployment-state access | No | No direct grant; workload access can reach credentials and customer data |
| Azure IAM, Kubernetes RBAC, cluster-admin credentials, or bootstrap administration | No | No direct grant |
| AKS node-pool changes or general infrastructure lifecycle | No | Excluded from the current definitions |

### Permission files and assignments

Each component has a separate role definition. Enabling the package does not
grant those roles to Deployment. Repeat the Observer configuration in
each regional bootstrap to cover enrolled data planes across regions.

| Component | Permission source | Assignment scope | Regional behavior |
| --- | --- | --- | --- |
| Observer: Azure inspection | [observer-management.json](../modules/byoc-bootstrap/permissions/roles/human/observer-management.json) | Every enrolled workload group | Standing assignment to each supplied Observer group |
| Observer: AKS connection and metadata | [observer-kubernetes.json](../modules/byoc-bootstrap/permissions/roles/human/observer-kubernetes.json) | Each verified cluster in `observer_aks_clusters` | Standing assignment to each supplied Observer group |
| Diagnostics: service settings and recovery | [diagnostics-management.json](../modules/byoc-bootstrap/permissions/roles/human/diagnostics-management.json) | individually approved PostgreSQL, Redis, and Front Door resources | Optional group binding per target in the example |
| Diagnostics: workload troubleshooting | [diagnostics-kubernetes.json](../modules/byoc-bootstrap/permissions/roles/human/diagnostics-kubernetes.json) | approved application namespaces under an AKS cluster | Optional group binding per target in the example |
| Diagnostics: collected application logs | [diagnostics-logs.json](../modules/byoc-bootstrap/permissions/roles/human/diagnostics-logs.json) | approved dedicated Log Analytics workspace inside an enrolled group; shared-workspace isolation is unqualified | Optional group binding per target in the example |

Azure inspection includes matching resources added later to an enrolled
group. Only the Kubernetes role allows cluster-user credential retrieval.
Its metadata and metrics access spans the selected cluster, including all
namespaces. Each new cluster needs a separate entry. See the
[upgrade steps](../examples/byoc-bootstrap/README.md#upgrade-an-earlier-observer-installation)
for earlier installations.

The human definitions include the protected bootstrap group and enrolled
workload groups in their assignable scopes. This requires bootstrap authority
for definition changes; **it does not grant access to bootstrap**. No human assignments
are made at subscription, bootstrap, state-container, node-group, or shared
network scopes. Deployment's direct delegation excludes the installed human
role IDs for assignment creation/update and deletion.

The [regional example](../examples/byoc-bootstrap/support.tf) creates a
persistent group grant per `diagnostics_targets` entry. PIM governs temporary
membership. Review `diagnostics_assignments` across regions because a single
activation covers all targets assigned to that group. The example rejects
`kube-*` namespaces. The customer must verify workload ownership and workspace
dedication before granting access.

### Permission choices and limits

Observer uses enumerated operations rather than generic Reader, Monitoring
Reader, or a wildcard Kubernetes reader. Broad Azure reads can include log
queries; pod/controller reads can disclose literal environment values and
workload configuration. Those reads belong to Diagnostics. See [Azure log
permissions](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/manage-access#resource-permissions)
and the [Kubernetes Pod API](https://kubernetes.io/docs/reference/kubernetes-api/workload-resources/pod-v1/).
Names, tags, labels, annotations, and metric dimensions can still carry
customer-supplied text. Observer does not guarantee metadata is free of sensitive
information.

On [clusters without Entra integration](https://learn.microsoft.com/en-us/azure/aks/control-kubeconfig-access),
cluster-user credentials can grant administrator access. Before assigning the
Kubernetes role, [Terraform](../modules/byoc-bootstrap/human_permissions.tf)
reads each selected cluster and requires managed Entra integration, Azure
RBAC for Kubernetes authorization, Kubernetes RBAC and disabled local accounts.
Missing settings or a failed read block the grant.

These checks apply when Terraform reads the cluster. They do not monitor
later changes or revoke an existing assignment when a check fails. Review
tenant, admin groups, other role bindings and network access independently.
Remove access before replacing a cluster or weakening its authentication.
Reusing a cluster name can reuse the same Azure resource ID.

Health and metrics inspection also require the applicable service providers,
including `Microsoft.ResourceHealth` and `Microsoft.Insights`, to be registered
by the customer administrator. Provider registration is outside Observer's
delegated scope.

Diagnostics workload writes allow creating/changing Deployments and StatefulSets,
including images, environment, and service-account selection. These permissions
are broader than restart/scale commands. Exec and changed workloads can use
available credentials and network paths. Omitting direct Secret and RBAC
operations does not establish data isolation or prevent use of a privileged
workload identity. Admission controls and workload credentials affect resulting
authority. PostgreSQL parameter changes can affect security, logging, and
availability.

The collected-log definition uses registered workspace permissions: workspace
metadata, query execution, and the specific `ContainerLogV2` table read. This is
Microsoft's legacy table-access method. Bootstrap creates the definition only;
log query behavior has not been qualified. See [Microsoft's table-access
guidance](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/manage-table-access#configure-table-level-access-legacy-method).

A workspace assignment covers **all records in that workspace's
`ContainerLogV2` table**, including every cluster and namespace sending logs
there. A Kubernetes namespace assignment does not filter them. Use only an
approved dedicated workload log workspace inside enrolled scopes; shared
workspaces need separately qualified isolation. The definition grants no
all-table wildcard, audit-table read, or collection/export administration.
Do not treat this as a resource-scoped AKS log grant or independently enforced
row filtering.

Live pod-log commands, legacy `ContainerLog`, other log backends, custom-resource
APIs, Managed Redis recovery, and node-pool scaling still need permission review
or qualification. Node-pool writes allow creation/configuration changes, so they
cannot be described as scaling-only.

Other grants remain additive. The accepted [Deployment workload IAM authority](dynamic-runtime-iam.md#human-access-and-customer-governance)
also remains relevant; these profiles do not establish an independent
customer-approval boundary. The [Diagnostics guide](diagnostics.md) describes
the intended two-hour request cap and its difference from token/session expiry.

## Review and permission changes

Review the permission files, assignment map, customer-specific scopes and trust,
and any additional effective grants together. Names and reserved identifiers
are populated by bootstrap. Runtime workload roles remain dynamic; these files
define bootstrap-owned authority rather than an expected inventory of runtime
roles.

A reviewed module version supplies both the Terraform wiring and these
permission files. Updating the data-plane module does not update bootstrap
permissions automatically. Broader grants or new enrolled groups require a
customer bootstrap review and application.
