# Bootstrap permission files

[Permission guide and assignment map](../../../managed-byoc-v2/permissions.md) · [Bootstrap module](../README.md)

The files below are consumed by the Terraform bootstrap. They ship with this
submodule; customers do not maintain a second set of permission documents.
The preview uses separate installation settings for Deployment and human roles.

| File | Purpose |
| --- | --- |
| [deployment-author.json](roles/deployment-author.json) | Runtime role-definition management permissions |
| [deployment-assignments.json](roles/deployment-assignments.json) | Runtime assignment-management permissions |
| [operation-record-writer.json](roles/operation-record-writer.json) | Write/add operation records in designated containers |
| [runtime-role-content.json](guardrails/runtime-role-content.json) | Native Azure Policy rule for runtime role contents |
| [runtime-assignments.tftpl](conditions/runtime-assignments.tftpl) | Assignment-condition text with customer-specific exclusions |

The role files use Azure's `permissions` property with `actions`, `notActions`,
`dataActions`, and `notDataActions`. They are permission bodies, not standalone
role-creation requests. Terraform supplies role names, descriptions, stable IDs,
and assignable scopes and maps every permission array into the AzureRM resource.
The Policy file contains the complete `if`/`then` rule.

The condition template takes the protected-principal and blocked-role GUID lists
from bootstrap. The [permission guide](../../../managed-byoc-v2/permissions.md#assignment-conditions)
describes those values and their limits. Terraform supplies actual principal IDs,
role IDs, scopes, assignments, and dependencies; it does not maintain another
copy of the custom action lists or Policy rule.

Microsoft built-in roles remain references to their Microsoft-owned definitions.
Their identities, scopes, and conditions are part of the assignment map; the
custom JSON files alone are not the complete effective-access reference.

## Human permissions

The five [Observer and Diagnostics permission bodies](roles/human/README.md) are
canonical inputs to `human_permissions.tf`. With `enable_human_permissions=true`,
Terraform creates their definitions, mapping all four permission/exclusion
arrays. Each group in `observer_groups` receives management inspection in
every enrolled workload group and Kubernetes access only on the clusters in
`observer_aks_clusters`. The regional example binds Diagnostics roles
separately at individual targets.

See the [capability and assignment map](../../../managed-byoc-v2/permissions.md#human-profiles)
for scopes, direct-delegation exclusions, and remaining live qualification.
Human role IDs, names, assignable scopes, and assignments are supplied by HCL;
the operation lists remain in JSON.
