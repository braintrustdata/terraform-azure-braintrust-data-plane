# AKS authentication

The module can configure managed Microsoft Entra authentication for the AKS
cluster it creates. Pod Workload Identity, which authenticates application pods
to Azure services, remains enabled independently.

## Configuration

The default example already sets `create_aks_cluster = true`. Uncomment the
`aks_authentication` block in `examples/default/main.tf` and supply the object
ID of an existing administrator group in the subscription tenant.

```hcl
aks_authentication = {
  admin_group_object_ids = ["11111111-1111-1111-1111-111111111111"]
}
```

This enables managed Entra authentication, uses Azure RBAC for Kubernetes
authorization, and disables local accounts. It does not create Entra groups,
users, custom roles, Azure role assignments, or Kubernetes role bindings.
Configured administrator groups are an explicit broad customer administration
path; use separately scoped assignments for routine access.

| Setting | Default when the object is supplied | Behavior |
| --- | --- | --- |
| `tenant_id` | Subscription tenant | Entra tenant used to authenticate cluster users. Azure RBAC requires the subscription tenant. |
| `azure_rbac_enabled` | `true` | Authorize Entra identities through Azure role assignments for Kubernetes access. Set `false` to manage their permissions through native Kubernetes RBAC. |
| `admin_group_object_ids` | Empty set | Existing Entra group object IDs that receive cluster administrator access. No group is selected automatically. |
| `local_account_disabled` | `true` | Disable retrieval of static local cluster credentials, including `az aks get-credentials --admin`. Set `false` explicitly when retaining local accounts is necessary. |

Leaving `aks_authentication` unset or `null` preserves the previous configuration:
no managed Entra block and local accounts enabled. The setting requires
`create_aks_cluster = true`; configure externally managed clusters through their
own infrastructure configuration.

For Entra sign-in with native Kubernetes authorization, use:

```hcl
aks_authentication = {
  azure_rbac_enabled     = false
  admin_group_object_ids = ["11111111-1111-1111-1111-111111111111"]
}
```

## Access and outputs

Install Azure CLI, `kubectl`, and `kubelogin`. A caller needs permission to retrieve
the cluster's user kubeconfig, for example the Azure Kubernetes Service Cluster
User Role, as well as the applicable Kubernetes authorization. Retrieving a
kubeconfig alone does not grant access to Kubernetes resources.

```bash
az login --tenant <subscription-tenant-id>
az aks get-credentials --resource-group <resource-group> --name <cluster-name>
kubectl get nodes
```

`kubectl get nodes` requires cluster-wide node-read permission; it is appropriate
for the configured administrator, not a test every restricted identity should pass.
Use `aks_cluster_id` as the scope for separately managed Azure access assignments.
The output is `null` when the module does not create AKS. The existing `kube_config`
output is marked sensitive; prefer user sign-in rather than distributing that output.

With Azure RBAC enabled, you can leave the administrator group set empty and
assign access separately using the resource ID from `terraform output aks_cluster_id`
in the default example. With native Kubernetes RBAC, configure an administrator
group when creating a cluster with local accounts disabled. Otherwise you may
have no way to create the initial RoleBindings or ClusterRoleBindings. On an
existing cluster, verify any externally managed bindings before removing access.

## Existing clusters

1. Review the Terraform plan for the pinned AzureRM provider version, including any
   proposed replacement. Keep the existing configuration if the plan is not acceptable.
2. Establish the customer administrator group or other administrator assignment and
   the permission to retrieve user credentials. If necessary, initially enable Entra
   with `local_account_disabled = false` to validate the replacement access path.
3. Verify fresh Entra sign-in and intended permissions before disabling local accounts.
   Update any clients that use local certificates, including Helm or Kubernetes
   provider configurations. Authentication changes do not provide network connectivity
   to the API server.
4. Disable local accounts. On existing clusters, separately rotate cluster certificates
   to revoke previously issued local credentials, planning for the operational impact.
5. Verify `az aks get-credentials --admin` is rejected, and test allowed and denied
   operations using fresh user credentials.

Treat enabling Entra as a migration. Setting this object back to `null` is not a
documented rollback procedure; review the provider plan and AKS restrictions first.

## Validation

Mocked Terraform tests cover legacy behavior, managed Entra defaults, native Kubernetes
RBAC, explicit local-account retention, tenant/group validation, and resource-ID output
wiring. They do not establish live AKS authentication or authorization behavior.
Run the documented access checks in a sandbox with tenant-local test identities;
Okta or cross-tenant federation is not needed for that first qualification.

## References

- [Managed Entra authentication](https://learn.microsoft.com/en-us/azure/aks/entra-id-control-plane-authentication)
- [Azure RBAC for Kubernetes authorization](https://learn.microsoft.com/en-us/azure/aks/entra-id-authorization)
- [Local accounts and certificate rotation](https://learn.microsoft.com/en-us/azure/aks/local-accounts)
