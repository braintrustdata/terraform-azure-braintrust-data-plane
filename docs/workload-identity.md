# Workload identity names

`workload_identity` sets the effective application namespace and service account
names used in federated identity subjects. Defaults preserve the existing
`braintrust` namespace and `braintrust-api`, `brainstore` and
`braintrust-loop-runtime` accounts. Resource names, addresses and permission
scopes are unchanged. API and Brainstore share the application managed identity.
Loop retains its separate identity.

```hcl
workload_identity = {
  namespace = "observability"
  service_accounts = {
    api          = "bt-api"
    brainstore   = "bt-store"
    loop_runtime = "bt-loop"
  }
}
```

The `workload_identity_configuration` output exposes the effective names.
Use its namespace as the Helm release namespace with
`global.createNamespace=false`, or set `global.createNamespace=true` and
`global.namespace` to that namespace. Set `api.serviceAccount.name`,
`brainstore.serviceAccount.name` and `loopRuntime.serviceAccount.name` to the
corresponding values. The Loop overlay now includes its effective account name.
It does not set the Helm release namespace.

Changing a subject invalidates tokens from the old namespace/account. Coordinate
the application rollout with the Terraform change. A zero-downtime migration
between subjects is outside this interface. Do not rename installer or sandbox
controller accounts using this input. Their federation remains internal to the
sandbox implementation.

With a caller-managed runtime identity, set `create_loop_runtime_identity=false`
and supply both IDs. Configure that identity's federation and blob permissions
separately using the same effective namespace/account. With an external app
cluster, configure application identities and federation outside this module.
