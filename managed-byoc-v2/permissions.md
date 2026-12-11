# Permission reference

[Back to overview](README.md#start-here) · [Deployment ownership](deployment.md)

Review the assignment map together with the custom permission files, built-in
role definitions, and conditions below. The customer-applied Terraform bootstrap
consumes these files directly and supplies customer-specific identity and scope
values. Customers do not maintain a separate copy of the permission documents.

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
