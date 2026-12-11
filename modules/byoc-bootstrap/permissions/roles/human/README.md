# Human permission files

[Capabilities and assignment map](../../../../../managed-byoc-v2/permissions.md#human-profiles)

Terraform consumes these permission bodies when
`enable_human_permissions=true`. They are review-stage definitions; live human
authorization has not been qualified.

Observer combines `observer-management.json` and `observer-kubernetes.json`.
When `observer_groups` supplies existing customer-tenant Entra group object IDs,
bootstrap assigns both components to those groups in every enrolled workload
resource group. An empty map creates definitions without granting human access.

Diagnostics retains Observer and adds `diagnostics-management.json`,
`diagnostics-kubernetes.json`, and, where the log prerequisites are met,
`diagnostics-logs.json`. Bootstrap creates their definitions and exposes their
IDs, but creates no Diagnostics assignments. Temporary activation, expiry, and
workforce integration remain separate work.

The JSON uses Azure's `permissions` structure. Terraform supplies names, stable
IDs, assignable scopes, and optional Observer assignments. The protected
bootstrap group is included in definition assignable scopes to require bootstrap
authority for definition changes; it receives no human assignment. Installed
human role IDs are also excluded from Deployment's direct assignment delegation.
These controls do not resolve the accepted transitive workload IAM limit.

The [permission guide](../../../../../managed-byoc-v2/permissions.md#human-profiles)
describes actual Observer scopes, intended Diagnostics activation scopes, and
the operational limits. Empty exclusion arrays are not explicit denies, and
permission bodies do not enforce the two-hour request cap.
