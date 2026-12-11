# Permission reference

[Back to overview](README.md#start-here) · [Deployment ownership](deployment.md)

Review the assignment map together with the custom permission files, built-in
role definitions, and conditions below. The customer-applied Terraform bootstrap
consumes the installed Deployment files directly and supplies customer-specific
identity and scope values. Customers do not maintain a separate copy of those
permission documents. The [human profiles](#human-profiles-review-drafts) are
review drafts and are not consumed by Terraform or installed yet.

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
  roles.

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

## Human profiles (review drafts)

**First-pass definitions, not installed or role-tested.** Observer is the
standing inspection baseline. Diagnostics retains that baseline and adds
temporary troubleshooting and recovery access, following the composition of the
[AWS managed BYOC profiles](https://github.com/braintrustdata/terraform-aws-braintrust-data-plane/tree/main/managed-byoc).
These files describe permissions; federation, human assignments, activation,
and expiry remain separate work.

### Capability map

| Capability | Observer | Diagnostics, including Observer |
| --- | --- | --- |
| Azure resource inventory, selected platform properties, health, and metrics | Yes, in enrolled workload groups | Same |
| Kubernetes node/namespace metadata and CPU/memory metrics | Yes, at approved clusters | Same |
| Pod/controller specifications, ConfigMaps, events, and service routing | No | Read in approved namespaces; these can contain sensitive configuration |
| Restart or scale application workloads | No | Delete pods; create/update Deployments and StatefulSets in approved namespaces |
| Interactive workload sessions | No | Pod exec in approved namespaces |
| PostgreSQL recovery | No | Restart and read/update server parameters on approved servers |
| Redis service settings | No | Read settings for legacy Redis and Azure Managed Redis |
| Redis recovery | No | Legacy Redis force reboot only; can cause data loss |
| Historical application logs | No | `ContainerLogV2` resource-context queries for approved AKS clusters, where collection/access prerequisites are met |
| Direct Secret, Key Vault secret/key, Blob content, or deployment-state access | No | No direct grant; workload access can reach credentials and customer data |
| Azure IAM, Kubernetes RBAC, cluster-admin credentials, or bootstrap administration | No | No direct grant |
| AKS node-pool changes or general infrastructure lifecycle | No | Not included in this draft |

### Permission files and intended assignments

The table is an intended assignment map, not an installed grant map. Repeat the
approved assignments for enrolled data planes in each region. Covering multiple
regions does not require a subscription-wide grant. Each row represents a
separate role with its own assignment scope.

| Profile component | Permission source | Intended assignment scope |
| --- | --- | --- |
| Observer: Azure inspection | [observer-management.json](../modules/byoc-bootstrap/permissions/drafts/human/observer-management.json) | Each enrolled workload resource group |
| Observer: AKS connection and metadata | [observer-kubernetes.json](../modules/byoc-bootstrap/permissions/drafts/human/observer-kubernetes.json) | Each approved AKS cluster |
| Diagnostics: service settings and recovery | [diagnostics-management.json](../modules/byoc-bootstrap/permissions/drafts/human/diagnostics-management.json) | Individually approved PostgreSQL, Redis, and Front Door resources |
| Diagnostics: workload troubleshooting | [diagnostics-kubernetes.json](../modules/byoc-bootstrap/permissions/drafts/human/diagnostics-kubernetes.json) | Each approved application namespace under its AKS cluster |
| Diagnostics: collected application logs | [diagnostics-logs.json](../modules/byoc-bootstrap/permissions/drafts/human/diagnostics-logs.json) | Each approved AKS cluster, not the shared Log Analytics workspace |

AKS permission bodies use Azure `dataActions` for Kubernetes resources, in
addition to management `actions` for retrieving user connection configuration.
The intended configuration requires Entra-integrated AKS, Azure RBAC for
Kubernetes authorization, and disabled local accounts. The JSON does not enforce
those cluster settings. The connection action retrieves user configuration;
it does not itself grant Kubernetes cluster-admin. See [Microsoft's custom-role
and namespace-scope guidance](https://learn.microsoft.com/en-us/azure/aks/entra-id-authorization#create-custom-roles-definitions).

Cluster metadata access includes all namespace names and node metadata at the
approved cluster. Application troubleshooting is intended for explicitly
approved namespaces; it does not include `kube-system` by default. Infrastructure
in AKS-managed node groups or shared customer networks needs a separately
reviewed scope; enrollment of the main workload group does not include it.

### Permission choices and limits

Observer uses enumerated operations rather than generic Reader, Monitoring
Reader, or a wildcard Kubernetes reader. Broad Azure read permissions can include
log queries; pod and controller reads can disclose literal environment values
and workload configuration. Those reads belong to Diagnostics. See [Azure log
access permissions](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/manage-access#resource-permissions)
and the [Kubernetes Pod API](https://kubernetes.io/docs/reference/kubernetes-api/workload-resources/pod-v1/).
Resource names, tags, labels, annotations, and metric dimensions can still carry
customer-supplied text; Observer is not a guarantee that metadata contains no
sensitive information.

Diagnostics workload writes are broader than restart/scale commands: they allow
creating or changing Deployments and StatefulSets, including images, environment,
and service-account selection. Exec and changed workloads can use credentials
and network paths available to the workload. Namespace assignments and omission
of direct Secret or RBAC operations do not establish data isolation or prevent
use of a more privileged workload identity. Pod admission controls and workload
credentials affect the resulting authority. PostgreSQL parameter changes can
also affect security, logging, and availability. These are operational powers,
not a data-blind support profile.

Historical log access uses Microsoft's documented table-specific resource
permission for `ContainerLogV2`, which Microsoft labels a legacy table-scoping
method. Its supported replacement needs review before operational use. The draft
requires a workspace that permits resource-context access, the Analytics table
plan, and records associated with the approved cluster through `_ResourceId`. It can read
records from **all namespaces associated with that cluster**; a Kubernetes
namespace assignment does not filter historical logs. It grants neither
workspace-wide queries nor AKS audit tables. Shared-cluster log access therefore
needs an explicit review. See [Microsoft's access-mode requirements](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/manage-access)
and the [ContainerLogV2 table reference](https://learn.microsoft.com/en-us/azure/azure-monitor/reference/tables/containerlogv2).

Live pod-log commands still need authorization qualification. Legacy
`ContainerLog` collection, other log backends, custom-resource APIs, Azure
Managed Redis recovery, and AKS node-pool scaling are not covered by the current
additions. Node-pool write authority also allows creation and configuration
changes, so it must not be described as scaling-only. These gaps require review before the profiles are operational.

These files have no bootstrap, directory, IAM-write, state-container, or direct
service-key grants. Other grants remain additive. The accepted [Deployment
workload IAM authority](dynamic-runtime-iam.md#human-access-and-customer-governance)
also remains relevant; these human profiles do not create an independent
customer-approval boundary. The [Diagnostics guide](diagnostics.md) describes
the intended two-hour request cap and why it is separate from token/session
expiry.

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
