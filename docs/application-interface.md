# Infrastructure inputs for application deployment

The infrastructure module creates AKS and Azure services. A separate application
stage will own the Helm release and ingress configuration. This document records
the handoff, including inputs still owned by that application stage.

## Audit

Reviewed module v2 after #50, Helm main at `7c0909b`, Azure Loop Helm #144 at
`c482588` and Redis #48 at `4806182`. For the license handoff, CI now renders Helm
main at `b839bba` and Azure Loop #144 at `03885d7`. These checks cover both
the default and customer-supplied license names.

| Requirement | Existing interface | Addition or application responsibility |
| --- | --- | --- |
| AKS identity and name | `aks_cluster_id`, `aks_cluster_name`, `resource_group_name` | Existing outputs sufficient |
| Provider connection | Sensitive raw `kube_config` | New sensitive `aks_kubernetes` contains host and base64 CA only. Authenticate separately |
| OIDC federation | Child-module issuer | New root `aks_oidc_issuer_url`. Effective names in `workload_identity_configuration` |
| Workload identity IDs | `workload_identity_client_id`, `workload_identity_principal_id`, `azure_tenant_id` | Existing IDs sufficient for API, Brainstore and CSI. External clusters need caller-managed identities |
| Application vault and secrets | Vault outputs were empty for caller-provided vaults. Some connection-string names existed only in children | New `application_key_vault` returns ARM ID, name and five secret names. Existing outputs remain unchanged |
| PostgreSQL | Database host, name, username and password secret references | Connection-string secret name is in `application_key_vault.secret_names`. No connection-string value is exposed |
| Redis | `redis_hostname`, `redis_ssl_port` and password reference | Connection-string secret name is in `application_key_vault.secret_names`. Reconcile with #48's active-backend outputs before final qualification |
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
  names, never secret values.
- Merge `helm_object_storage_values` under `objectStorage.azure`.
- Use `aks_workload_placement.services` for API, Gateway and Loop node selectors
  and `.brainstore` for every enabled Brainstore role. Set cache budgets for the
  chosen VM/disk sizes. The application stage must choose resources and replicas.
- Merge `loop_runtime_helm_values` when present. An explicit Loop opt-out returns
  null. Helm release/chart versions and images remain explicit app-stage inputs.

`tests/helm/check_contract.py` consumes only outputs from mocked Terraform tests
and verifies each workload's service account and placement, identity annotations,
namespaces and CSI secret mappings against pinned charts. It exercises namespace
creation and release namespaces, default and custom names and Gateway enabled.
Main is checked with Loop disabled. The #144 candidate is checked with Loop enabled and disabled. It is a test
adapter, not a supported deployment tool. It proves rendering, not connectivity,
secret delivery or a working application.

## Executor connectivity inventory

| Operation | Endpoint/path | Remaining qualification |
| --- | --- | --- |
| Azure infrastructure and RBAC | Azure Resource Manager | Standing Deployment permissions and network policy |
| Application secrets and CMKs, including checkpoint CMK | Application Key Vault data endpoint | Public runner path by default, allowlisted egress if configured. Private-only requires runner reachability throughout Terraform refresh/apply/destroy |
| Sandbox TLS/PKI | Private sandbox vault, used by installer and runtime in AKS | DNS, workload identity, RBAC and CSI reads from both cluster paths |
| Sandbox installer Job | Sandbox Kubernetes API via the sandbox provider | AWS runner reachability, authorized IP ranges, Entra authentication and RBAC |
| Future Helm release | Application Kubernetes API | Same provider/network questions, separately from customer ingress |
| Storage resources | Current AzureRM uses ARM for these resource definitions | Recheck any Blob API tools and future Azure Blob remote-state backend separately. Backend I/O needs data-endpoint access |
| PostgreSQL/Redis | Infrastructure via Azure APIs, application traffic over private service endpoints | Provider/runtime connectivity and migration with final component revisions |

No standard profile requires private cross-cloud connectivity for Key Vault.
Default application vault access remains public HTTPS with RBAC, plus private
endpoints for workloads. Static egress allowlists remain optional until executor
egress is established. See [Key Vault networking](key-vault-networking.md).

## Next qualification

Reconcile Redis #48 before qualifying the selected complete profile. Keep Helm
#144 unmerged until its pinned artifact is exercised end to end using the future
application module. Test the default-on Loop profile and explicit opt-out,
private vault and TLS refresh, a real agent session, upgrades and rollback,
worker replacement/drain, ingress health/TLS/streaming and safe teardown. No new
live Azure resources were deployed for this infrastructure preparation.


## Managed Gateway API frontend

Opt in with `aks_gateway_api` to prepare the application cluster and reserve its
optional public frontend. Pass the `aks_gateway_api` output to the application
root alongside the cluster connection fields. It carries the configured mode,
GatewayClass and public IP references. See [Gateway API setup and lifecycle](gateway-api.md)
for the network boundary, Service annotations and application-before-infrastructure
removal order.

## License and database initialization

`application_key_vault.secret_names.brainstore_license_key` now resolves either
the existing module-managed name or `existing_brainstore_license_key_secret_name`
in the supplied application vault. The application-stage input structure and CSI
mapping stay the same. `brainstore_license` exposes non-secret ownership and
rotation references for callers. See [licensing](licensing.md) and the
[bootstrap contract](bootstrap-contract.md).

Configure provider-managed PostgreSQL restarts in the infrastructure root and
complete static configuration before application migrations. See
[PostgreSQL initialization](postgresql-initialization.md). An empty Terraform
plan alone does not prove an older pending restart has been cleared.
