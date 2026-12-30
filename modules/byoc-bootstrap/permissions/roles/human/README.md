# Human permission files

[Capabilities and assignment map](../../../../../managed-byoc-v2/permissions.md#human-profiles)

Terraform consumes these permission bodies when
`enable_human_permissions=true`. Role creation and a group-bound Observer test
principal passed isolated checks. Integrated workload access remains under review.

Each group in `observer_groups` receives `observer-management.json` in every
enrolled workload resource group. Only explicitly listed clusters that pass
the [AKS checks](../../../../../managed-byoc-v2/permissions.md#permission-choices-and-limits)
receive an assignment of `observer-kubernetes.json` for each group. This second
role contains the cluster-user credential action. Omit `observer_aks_clusters`
to grant management inspection alone.

Engineers keep Observer separately. Diagnostics adds `diagnostics-management.json`,
`diagnostics-kubernetes.json`, and, where the log prerequisites are met,
`diagnostics-logs.json`. The log role is scoped to the `ContainerLogV2` table
in a dedicated Log Analytics workspace. A namespace restriction does not
filter the table. The module creates role definitions. The [regional example](../../../../../examples/byoc-bootstrap/README.md#directory-managed-support)
binds them to the Diagnostics group at approved scopes. PIM controls temporary
membership in the group.

The JSON uses Azure's `permissions` structure. Terraform supplies names, stable
IDs, assignable scopes, and standing Observer assignments for supplied groups. The protected
bootstrap group is included in definition assignable scopes to require bootstrap
authority for definition changes; it receives no human assignment. Installed
human role IDs are also excluded from Deployment's direct assignment delegation.
These controls do not resolve the accepted transitive workload IAM limit.

The [permission guide](../../../../../managed-byoc-v2/permissions.md#human-profiles)
describes actual Observer scopes, Diagnostics target scopes, and
the operational limits. Empty exclusion arrays are not explicit denies, and
permission bodies do not enforce the two-hour request cap.
