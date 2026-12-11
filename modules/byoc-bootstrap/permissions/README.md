# Bootstrap permission files

[Permission guide and assignment map](../../../managed-byoc-v2/permissions.md) · [Bootstrap module](../README.md)

These files are the permission sources consumed by the Terraform bootstrap.
They ship with this submodule; customers do not copy or edit a second set of
policy documents to install it.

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
