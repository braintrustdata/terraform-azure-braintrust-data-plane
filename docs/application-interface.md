# Infrastructure inputs for application deployment

The infrastructure module creates AKS and Azure services. The application
stage uses these outputs to configure Helm and ingress.

## Infrastructure outputs

| Requirement | Existing interface | Addition or application responsibility |
| --- | --- | --- |
| AKS identity and name | `aks_cluster_id`, `aks_cluster_name`, `resource_group_name` | Existing outputs sufficient |
| Provider connection | Sensitive raw `kube_config` | New sensitive `aks_kubernetes` contains host and base64 CA only. Authenticate separately |
| OIDC federation | Child-module issuer | New root `aks_oidc_issuer_url`. Effective names in `workload_identity_configuration` |
| Workload identity IDs | `workload_identity_client_id`, `workload_identity_principal_id`, `azure_tenant_id` | Existing IDs sufficient for API, Brainstore and CSI. External clusters need caller-managed identities |
| Application vault and secrets | `application_key_vault` provides the vault ID, name and secret names | `brainstore_license` identifies the [license owner and rotation marker](licensing.md) without exposing the value |
| PostgreSQL | Database host, name, username and password secret references | Connection-string secret name is in `application_key_vault.secret_names`. No connection-string value is exposed |
| Redis | `redis_hostname`, `redis_ssl_port` and password reference | Connection-string secret name is in `application_key_vault.secret_names`. Use the configured cache endpoint |
| Blob | Account ID/name, endpoint and `helm_object_storage_values` | Existing outputs sufficient. With caller-managed containers, supply their names to the app stage |
| Workload placement | Pool names were internal | New `aks_workload_placement` returns selectors for services and Brainstore using actual pool names |
| Cache sizing and storage class | Azure Container Storage extension in infrastructure | Helm's current Azure templates select `local`. Cache requests and disk/memory budgets are deployment sizing choices |
| Gateway | Uses application secrets and services | Helm enablement, rollout/scaling and API routing remain application settings. No new identity is required by the reviewed templates |
| Loop | `sandbox_service`, `sandbox_service_kubernetes`, `loop_runtime_helm_values` | Keep the existing overlay. It now includes the effective runtime account name. Merge it after base values |
| Ingress | VNet, subnet, Front Door and Private Link outputs | Select architecture and ownership in the application work. Avoid two states owning the same Front Door resources |

New outputs contain infrastructure references only. `aks_kubernetes` remains
sensitive because it derives from provider kubeconfig fields. It contains no
client certificate, private key, password or token. It is null if the provider
cannot return connection fields. The application stage must check this or supply
its own connection configuration. Existing sensitive
`kube_config` remains available. The new application vault name is derived from
its ARM ID and requires no additional lookup or privilege.

## Mapping to Helm

- Match the effective namespace and account names as described in
  [workload identity configuration](workload-identity.md).
- Set `azure.tenantId`, `azure.keyVaultName` and `azure.keyVaultCSIclientID` from
  the tenant, application vault name and workload client ID outputs.
- Set both `api.serviceAccount.azureClientId` and
  `brainstore.serviceAccount.azureClientId` to the application workload client ID.
- Map `application_key_vault.secret_names` to `azureKeyVaultDriver.secrets`.
  Use `REDIS_URL`, `PG_URL`, `BRAINSTORE_LICENSE_KEY`, `FUNCTION_SECRET_KEY` and
  `AZURE_STORAGE_CONNECTION_STRING` as the Kubernetes secret keys. Use secret
  names, never secret values. Map `secret_names.brainstore_license_key` to
  `BRAINSTORE_LICENSE_KEY` even when the customer supplies a custom name.
- Merge `helm_object_storage_values` under `objectStorage.azure`.
- Use `aks_workload_placement.services` for API, Gateway and Loop node selectors
  and `.brainstore` for every enabled Brainstore role. Set cache budgets for the
  chosen VM/disk sizes. The application stage must choose resources and replicas.
- Merge `loop_runtime_helm_values` when present. An explicit Loop opt-out returns
  null. Helm release/chart versions and images remain explicit app-stage inputs.

## Executor connectivity inventory

| Operation | Required access |
| --- | --- |
| Infrastructure and RBAC | Azure Resource Manager and appropriate role assignments |
| Secrets and encryption keys | [Application Key Vault data endpoint](key-vault-networking.md) during refresh, apply and destroy |
| Loop TLS | Both clusters need private DNS and connectivity to the PKI vault. The installer and Loop Runtime use their own workload identities |
| Sandbox installer and Helm | The runner must reach each cluster's Kubernetes API with authorized credentials, independently of application ingress |
| Azure Blob state | Blob data endpoint access and permissions to read, write and lock state |
| PostgreSQL and Redis | Azure APIs for provisioning and private service endpoints for application traffic |

## Managed Gateway API frontend

Opt in with `aks_gateway_api` to prepare the application cluster and reserve its
optional public frontend. Pass the `aks_gateway_api` output to the application
root alongside the cluster connection fields. It carries the configured mode,
GatewayClass and public IP references. See [Gateway API setup and lifecycle](gateway-api.md)
for the network boundary, Service annotations and application-before-infrastructure
removal order.
