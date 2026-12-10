# AKS platform and workload identities

The module uses separate identities for AKS infrastructure management and
Braintrust application access to Azure services.

| Identity | Module-managed role | Scope | Purpose |
| --- | --- | --- | --- |
| AKS control plane (`aks_identity_client_id`) | Contributor | Deployment resource group | Manage Azure infrastructure used by the cluster |
| Braintrust workload (`workload_identity_client_id`) | Key Vault Secrets User | Configured Key Vault | Read application secrets through workload identity |
| Braintrust workload (`workload_identity_client_id`) | Storage Blob Data Contributor | Configured storage account | Access Braintrust application storage |

AKS also creates its own node resource group and kubelet identity. Its required
Azure-managed permissions are separate from the explicit assignments above.
The Key Vault CSI add-on is enabled, but the chart's workload-identity path uses
the Braintrust workload identity to mount application secrets.

## Permission boundary

Contributor at the deployment resource group is an intentional operational
baseline. Use a dedicated resource group, preferably in an isolated subscription,
to contain that management authority without maintaining a custom list of every
Azure operation required by AKS. Resources outside that group, such as an
existing VNet in another group, still require their own applicable permissions.

The module does not assign the control-plane identity the additional
`Azure Kubernetes Service RBAC Cluster Admin` or `Key Vault Secrets User` roles.
Cluster operators and installers need their own explicit access assignments;
application secrets and storage remain on the workload identity.

Contributor remains powerful: resource-management operations can enable indirect
data access. Removing the two extra assignments does not establish a data-blind
identity or prevent every route to Kubernetes administration. This identity is
for cluster operation, not restricted human inspection.

## Helm identity wiring

Use the `workload_identity_client_id` output for both application service
accounts and the Key Vault CSI client ID. This is the identity with the API and
Brainstore federated credentials and the application data grants.

```yaml
cloud: azure

azure:
  enableAzureKeyVaultDriver: true
  keyVaultName: "<configured-key-vault-name>"
  tenantId: "<azure_tenant_id>"
  keyVaultCSIclientID: "<workload_identity_client_id>"

api:
  serviceAccount:
    azureClientId: "<workload_identity_client_id>"

brainstore:
  serviceAccount:
    azureClientId: "<workload_identity_client_id>"
```

These are the identity-related values, not a complete application configuration.
Keep namespace and service-account names consistent with the module's federated
credentials. The existing defaults are namespace `braintrust` and service accounts
`braintrust-api` and `brainstore`.

## Upgrading from the previous grants

With other settings unchanged, the intended permission change removes the two
resource-group role assignments for Kubernetes Cluster Admin and Key Vault
Secrets User from the control-plane identity. The existing Contributor resource
address and application identity assignments are preserved. Review the Terraform
plan for your provider version and configuration before applying.

If external automation relies on the control-plane identity for Kubernetes
administration or application secrets, give that automation an appropriate
separate identity and grant before upgrading. The `aks_identity_client_id` and
`aks_identity_object_id` outputs still identify the control-plane identity; they
are not application workload credentials.

Qualify fresh provisioning, node scaling, internal load-balancer operations,
application secret mounts, and storage with the intended identities before
accepting the complete deployment profile. Mocked Terraform checks verify the
assignment contract, not effective Azure authorization or complete application
operation.

## References

- [AKS managed identities](https://learn.microsoft.com/en-us/azure/aks/managed-identity-overview)
- [Key Vault CSI workload identity](https://learn.microsoft.com/en-us/azure/aks/csi-secrets-store-identity-access)
- [Braintrust Helm chart](https://github.com/braintrustdata/helm/tree/main/braintrust)
