# Permission reference

[Back to overview](README.md#start-here) · [Deployment ownership](deployment.md)

Review the assignment map together with the custom permission files, built-in
role definitions, and conditions below. The customer-applied Terraform bootstrap
consumes the permission files directly and supplies customer-specific identity
and scope values. Customers do not maintain a separate copy of those documents.
The [human profiles](#human-profiles) are an independent opt-in preview; live
human authorization and temporary activation remain unqualified.

## Deployment assignment map

Every grant in this table goes to the regional Deployment managed identity.
“Always” grants are installed by the baseline bootstrap. “Enabled” grants require
`enable_deployment_permissions=true`; disabling that option does not remove the
baseline Contributor, state, or operation-record grants.

| Area | Role definition | Assignment scope | Installed | Assignment condition |
| --- | --- | --- | --- | --- |
| Infrastructure | [Contributor](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/privileged#contributor) | Every enrolled workload group | Always | None |
| Workload state | [Storage Blob Data Contributor](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/storage#storage-blob-data-contributor) | Each designated workload state container | Always | None |
| Operation records | [Custom record writer](../modules/byoc-bootstrap/permissions/roles/operation-record-writer.json) | Each designated operation-record container | Always | None |
| Runtime role authoring | [Custom role author](../modules/byoc-bootstrap/permissions/roles/deployment-author.json) | Every enrolled workload group | Enabled | No assignment condition; role writes are subject to the content Policy below |
| Runtime assignments | [Custom assignment manager](../modules/byoc-bootstrap/permissions/roles/deployment-assignments.json) | Every enrolled workload group | Enabled | [Recipient and role restrictions](#assignment-conditions) |
| Workload Blob data | [Storage Blob Data Contributor](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/storage#storage-blob-data-contributor) | Every enrolled workload group | Enabled | None |
| Workload keys | [Key Vault Crypto Officer](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/security#key-vault-crypto-officer) | Every enrolled workload group | Enabled | None |
| Workload secrets | [Key Vault Secrets Officer](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/security#key-vault-secrets-officer) | Every enrolled workload group | Enabled | None |
| Kubernetes administration | [AKS RBAC Cluster Admin](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles/containers#azure-kubernetes-service-rbac-cluster-admin) | Every enrolled workload group | Enabled | None |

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
excludes:

- Deployment's own principal and additional protected principal IDs supplied to
  bootstrap.
- Owner, User Access Administrator, and Role Based Access Control Administrator.
- This bootstrap's custom role-authoring, assignment-management, and record-writer
  roles, plus all five human roles when the human package is enabled.

The same recipient and role restrictions are checked against the request when
creating/updating a grant and the existing assignment when deleting it.
Terraform supplies the concrete GUID lists and condition version. The resulting
condition and assignment scopes are visible in the Terraform plan and Azure
assignment readback.

These conditions do not follow an identity through every later grant. An
existing privileged custom role assignable inside an enrolled group can provide
another route to IAM administration. This is the accepted native Azure workload
IAM tradeoff; see the [workload IAM limits and Microsoft reference](dynamic-runtime-iam.md#workload-iam-limits).

## Role-content Policy

The [runtime-role-content rule](../modules/byoc-bootstrap/permissions/guardrails/runtime-role-content.json)
is assigned at every enrolled workload group when the Deployment package is
enabled. It denies role-definition writes whose actions or data actions match
`Microsoft.Authorization/*` or contain a wildcard in the provider namespace.
Provider-specific wildcards remain possible.

This rule checks definition writes, not the permission contents of an existing
role during assignment. It is an additional safeguard, not a general ceiling
on every identity or grant inside a workload group.

## Human profiles

**Opt-in implementation; named human access is not yet qualified.**
`enable_human_permissions=true` creates five custom role definitions. Supplying
`observer_groups` also creates standing Observer assignments for existing
customer-tenant Entra groups; an empty map creates definitions only. Bootstrap
creates **no Diagnostics assignments**. Directory integration, temporary
activation, and expiry remain separate work.

Observer is the inspection baseline. Diagnostics retains Observer and adds
temporary troubleshooting and recovery access, following the composition of the
[AWS managed BYOC profiles](https://github.com/braintrustdata/terraform-aws-braintrust-data-plane/tree/main/managed-byoc).
See the [bootstrap inputs and example](../modules/byoc-bootstrap/README.md#human-permissions-preview)
to review the installation choices.

### Capability map

| Capability | Observer | Diagnostics, including Observer |
| --- | --- | --- |
| Azure inventory, selected platform properties, health, and metrics | In enrolled workload groups | Same |
| Kubernetes node/namespace metadata and CPU/memory metrics | All AKS clusters in enrolled groups | Same |
| Pod/controller specifications, ConfigMaps, events, and service routing | No | Read in approved namespaces; can contain sensitive configuration |
| Application recovery | No | Delete pods; create/update Deployments and StatefulSets in approved namespaces |
| Interactive workload sessions | No | Pod exec in approved namespaces |
| PostgreSQL recovery | No | Restart and read/update server parameters on approved servers |
| Redis service settings | No | Read legacy Redis and Azure Managed Redis settings |
| Redis recovery | No | Legacy Redis force reboot only; can cause data loss |
| Historical application logs | No | `ContainerLogV2` table queries in an approved dedicated Log Analytics workspace; effective access remains unqualified |
| Direct Secret, Key Vault secret/key, Blob content, or deployment-state access | No | No direct grant; workload access can reach credentials and customer data |
| Azure IAM, Kubernetes RBAC, cluster-admin credentials, or bootstrap administration | No | No direct grant |
| AKS node-pool changes or general infrastructure lifecycle | No | Excluded from the current definitions |

### Permission files and assignments

Each component has a separate role definition. Enabling the package does not
grant those roles to Deployment. Repeat the approved Observer configuration in
each regional bootstrap to cover enrolled data planes across regions.

| Component | Permission source | Assignment scope | Bootstrap behavior |
| --- | --- | --- | --- |
| Observer: Azure inspection | [observer-management.json](../modules/byoc-bootstrap/permissions/roles/human/observer-management.json) | Every enrolled workload group | Standing assignment to each supplied Observer group |
| Observer: AKS connection and metadata | [observer-kubernetes.json](../modules/byoc-bootstrap/permissions/roles/human/observer-kubernetes.json) | Every enrolled workload group, inherited by its AKS clusters | Standing assignment to each supplied Observer group |
| Diagnostics: service settings and recovery | [diagnostics-management.json](../modules/byoc-bootstrap/permissions/roles/human/diagnostics-management.json) | Intended activation scope: individually approved PostgreSQL, Redis, and Front Door resources | Definition only |
| Diagnostics: workload troubleshooting | [diagnostics-kubernetes.json](../modules/byoc-bootstrap/permissions/roles/human/diagnostics-kubernetes.json) | Intended activation scope: approved application namespaces under an AKS cluster | Definition only |
| Diagnostics: collected application logs | [diagnostics-logs.json](../modules/byoc-bootstrap/permissions/roles/human/diagnostics-logs.json) | Intended activation scope: approved dedicated Log Analytics workspace inside an enrolled group; shared-workspace isolation is unqualified | Definition only |

Observer's group-level assignments cover current and future matching resources,
including every AKS cluster created later in an enrolled group. Bootstrap can
therefore run first without a cluster inventory or a follow-up per-cluster
assignment. This includes all node/namespace metadata and CPU/memory metrics
inside each cluster. It also covers other matching resources colocated in an
enrolled group; enrollment is the customer-approved scope. See [Azure role
inheritance for AKS](https://learn.microsoft.com/en-us/azure/architecture/aws-professional/eks-to-aks/workload-identity).

The human definitions include the protected bootstrap group and enrolled
workload groups in their assignable scopes. This requires bootstrap authority
for definition changes; **it does not grant access to bootstrap**. Actual
Observer assignments are only at enrolled workload groups. No human assignments
are made at subscription, bootstrap, state-container, node-group, or shared
network scopes. Deployment's direct delegation excludes the installed human
role IDs for assignment creation/update and deletion.

Diagnostics scopes in the table are the intended activation contract, not an
implemented request or expiry gate. The future activation workflow must select
and enforce them. Its namespace scope excludes `kube-system` by default.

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

The AKS prerequisites must hold for **every cluster in an enrolled group**,
including future clusters: Entra integration, Azure RBAC for Kubernetes
authorization, and disabled local accounts. Permission definitions do not
enforce those settings or provide network access. On compatible clusters the
connection action returns configuration that requires Entra authentication.
On a non-Entra cluster, Microsoft documents that cluster-user credentials have
the same effect as cluster-admin credentials. Such clusters must not be exposed
through these group-level Observer assignments. See [Microsoft's kubeconfig
access guidance](https://learn.microsoft.com/en-us/azure/aks/control-kubeconfig-access).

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

An eventual assignment would cover **all records in that workspace's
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
