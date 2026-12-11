# Human permission review drafts

[Capabilities and intended scopes](../../../../../managed-byoc-v2/permissions.md#human-profiles-review-drafts)

These permission bodies are **review drafts**. Terraform does not load them,
create their role definitions, or assign them. They have not been role-tested.
The installed Deployment package is unchanged.

Observer combines `observer-management.json` and `observer-kubernetes.json`.
Diagnostics retains Observer and temporarily adds `diagnostics-management.json`
and `diagnostics-kubernetes.json`, plus `diagnostics-logs.json` where the approved
log collection supports it. The permission guide maps each file to its intended
assignment scope and describes capabilities and limits.

The JSON uses the same `permissions` structure as the installed custom-role
sources. Names, IDs, assignable scopes, assignments, and any future activation
mechanism are not defined here. Permission bodies alone do not constrain scope
or grant a two-hour expiry. Empty exclusion arrays are not explicit denies.

Do not install these as a subscription-wide bundle. Management inspection is
intended for enrolled workload groups; Kubernetes metadata, workload operations,
and historical logs have different cluster/namespace/resource scopes. No grant
to the protected bootstrap, its storage, or an AKS node group is implied.
