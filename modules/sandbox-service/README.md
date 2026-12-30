# Sandbox Service (Azure)

This module deploys the Loop sandbox workers: a dedicated AKS cluster of
Firecracker workers, in a dedicated subnet of the main data-plane VNet. It is
the Azure counterpart of the AWS `modules/sandbox-service` (Firecracker on EKS)
and of the GKE isolated workers.

## Enable it

Use a chart that supports `loopRuntime.sandbox.azureKeyVaultTls.keyVaultName`.
The application vault and the private sandbox vault have different names.
Keep `azure.keyVaultName` pointing to the application vault. A chart that
ignores the sandbox setting cannot mount the client certificate.

In your `module "braintrust"` block:

```hcl
# enable_loop_runtime defaults to true.
sandbox_service_version_tag = "v2.27.0" # release for the workers and Loop Runtime
# Only if the caller needs this grant on the sandbox cluster:
# sandbox_service_grant_terraform_cluster_admin = true
# sandbox_service_terraform_principal_id = "<stable-ci-principal-object-id>"
```

Loop is enabled by default. Supply the release tag and sandbox provider
configuration to provision its infrastructure and prepare the application Helm
values. Apply the generated values in the separate Helm deployment to start Loop
Runtime. This adds a dedicated AKS cluster, workers, storage and private endpoints.

Set `enable_loop_runtime = false` to opt out before provisioning. That path needs
no sandbox release tag or Kubernetes provider configuration. When upgrading from
an earlier preview with Loop disabled, explicitly set false to preserve that
configuration. For an installed service, follow the drain and removal steps
below before disabling it.

Earlier revisions of this unreleased preview used `create_sandbox_service`.
Rename that input to `enable_loop_runtime` with the same value. Resource
addresses are unchanged, so the rename requires no Terraform state migration.

Configure the sandbox provider and caller access below before applying.
The default example re-exports the overlay. For another Terraform root, add:

```hcl
output "loop_runtime_helm_values" {
  value = module.braintrust.loop_runtime_helm_values
}
```

`terraform apply` creates the cluster, installs the Sandbox Service chart, and
waits until the workers are ready. Then merge the `loop_runtime_helm_values`
output into the values of the main `braintrust` Helm chart (`cloud: azure`):

```bash
terraform output -json loop_runtime_helm_values > loop-runtime-values.yaml
helm upgrade braintrust oci://public.ecr.aws/braintrust/helm/braintrust \
  --namespace braintrust --values helm-values.yaml --values loop-runtime-values.yaml
```

The output sets the Loop Runtime workload identity and image tag, the sandbox
endpoint and image, the Key Vault secrets that hold the sandbox client
certificate, and the internal load balancer address of Loop's Git forward
proxy. Use namespace `braintrust` and service account `braintrust-loop-runtime`
for the managed federated identity. The overlay sets `loopRuntime.image.tag` to
`sandbox_service_version_tag`, so apply it last to keep the runtime on the same
release as the workers.

## Kubernetes provider

Skip this configuration when Loop is off. For Loop, map the caller's sandbox
alias to the module's Kubernetes provider. Use the sandbox API and CA from
`sandbox_service_kubernetes`. Before creating the installer namespace the
module reads `default/kube-root-ca.crt` and checks it against the AKS CA.

```hcl
provider "kubernetes" {
  alias                  = "sandbox_service"
  host                   = try(module.braintrust.sandbox_service_kubernetes.host, null)
  cluster_ca_certificate = try(base64decode(module.braintrust.sandbox_service_kubernetes.cluster_ca_certificate), null)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "kubelogin"
    args        = ["get-token", "--login", "azurecli", "--server-id", "6dae42f8-4368-4678-94ff-3960e28e3630"]
  }
}

module "braintrust" {
  # ...
  providers = {
    azurerm    = azurerm
    kubernetes = kubernetes.sandbox_service
  }
}
```

Do not pass a provider for the main cluster: the Job must run on the sandbox
cluster.

The module also uses the AzAPI provider for the sandbox private DNS link.
AzAPI does not read your `azurerm` provider block. If that block sets the
subscription, tenant or credentials, give AzAPI the same ones:

```hcl
provider "azapi" {
  subscription_id = "<your-azure-subscription-id>"
  tenant_id       = "<your-azure-tenant-id>"
}
```

The cluster API server accepts Entra ID tokens only. `kubelogin` renews the
token, because an apply can create the cluster and then wait up to two hours
for the installer Job; a fixed token can expire and fail the apply with
`401 Unauthorized`. With `--login azurecli`, Terraform and `kubelogin` must use
the same Azure CLI sign-in. For a service principal or managed identity runner,
use the matching `kubelogin` login mode (`spn`, `msi` or `workloadidentity`).

Both caller admin grants default to off. Give the Terraform caller permission
to read the CA and manage the installer namespace, service account, ConfigMap
and Job. Prefer stable CI principals and operator groups in
`sandbox_service_operator_principal_ids`, or supply access separately.
Alternatively, set `sandbox_service_grant_terraform_cluster_admin = true`
and `sandbox_service_terraform_principal_id` to the intended CI identity's
Entra object ID. Keep the same configured ID across CI and developer applies.
A developer needs separate operator/group access to run the installer resources.
The installer identity has its own sandbox admin assignment for chart RBAC.

The pinned Terraform ID can come from a managed identity created in the same
Terraform root. Operator IDs must be known during planning. When the optional
Terraform grant is enabled, omit that principal from the operator list because
its separate assignment already grants admin. Overlap is rejected with a
validation error, including a case-only match, once the ID is known.

Earlier previews assigned the optional grant to whoever ran Terraform.
Before upgrading a preview that enabled it, set the new principal input to
the ID already granted in Terraform state. This keeps the assignment stable.
Earlier previews also silently excluded the Terraform principal from the
operator list. Remove that redundant entry before upgrading, keeping the
separate pinned grant enabled. The remaining operator resource addresses are
unchanged.

Changing the configured ID intentionally replaces the grant, so arrange
replacement access first. The grant remains off by default.
The caller also needs [application vault access](../../README.md) to create
the deployment secrets and checkpoint encryption key.

## Runtime access

These are the direct grants the module creates when Loop is enabled. Review
inherited assignments too. In particular, resource-group-wide AKS admin or
Key Vault secret access also reaches sandbox resources in that group.

| Identity | Access and purpose |
| --- | --- |
| Loop Runtime on application AKS | Blob access to `brainstore` and `code-bundles` for state and artifacts. Reads the client certificate, client key and server CA from the PKI vault. |
| Installer Job | Gets and sets secrets by name across the dedicated PKI vault. Reads the single Brainstore license secret in the application vault. AKS RBAC Cluster Admin on the sandbox cluster lets Helm install cluster roles and bindings. |
| Sandbox kubelet | Blob access to `sandbox-filesystems` for checkpoints. All sandbox node pools share this identity. |
| Checkpoint storage account | Key Vault Crypto Service Encryption User on the checkpoint encryption key. |
| Sandbox AKS control plane | Network Contributor on the nodes subnet and Managed Identity Operator on the kubelet identity. |
| external-dns | Lists private zones in the resource group and has Private DNS Zone Contributor on the sandbox zone. |

The shared blob role reads container properties and allows reading, writing,
appending and deleting blobs within each assigned container. It cannot
delete containers. Loop receives no assignment on `responses` or the storage
account itself. Keep the PKI vault dedicated to sandbox TLS because the
installer can read and overwrite any secret there.

If you supply a Loop identity, configure its federation and blob access.
If `create_storage_container = false`, grant blob access on both application
containers to `sandbox_service.loop_runtime_principal_id` when you create them.
Verify access before deploying the Helm release.

## Vault isolation

The module creates a private, RBAC-enabled vault for the CA seed, server and
client bundles. It shares the VNet's Key Vault private DNS zone. When supplying
`key_vault_id`, also pass `sandbox_vault_private_dns_zone_id` for the linked
`privatelink.vaultcore.azure.net` zone. Allow one additional private endpoint
and DNS resolution from both clusters.

The installer maintains six named TLS secrets. Terraform waits for the Job
before granting Loop access to its three secrets. The shared application
workload gets no direct grant here. Terraform manages no secrets in the PKI
vault, so its caller needs no data role there.

### Certificate compatibility

New CA, server and client certificates include subject and authority key
identifiers for clients that enforce strict X.509 verification, including
Python 3.13's default TLS context. Existing bundles and trust roots are reused
without rotation. Applying this update does not repair certificates generated
by an earlier preview. For a disposable preview environment, reprovision its
sandbox infrastructure to generate fresh PKI. Existing installations require
coordinated certificate replacement across workers and Loop Runtime; do not
delete individual vault secrets to force regeneration. Automatic renewal and
certificate lifecycle management are not implemented by this change.

### Upgrading an earlier preview

Stop new sessions and drain workers with the original installer first. Preserve any caller grants still
needed by setting their flags explicitly. Review the plan for the DNS link
(now managed through AzAPI) and the new vault. An existing DNS link needs a
state handoff to the new resource before apply to avoid duplicate ownership.
Terraform releases the old TLS secrets in the application vault from state
without deleting them, because the Key Vault management API cannot delete a
secret. A fresh vault generates new trust roots. Coordinate the worker and
client rollout, delete the superseded `<deployment>-sandbox-*` secrets from
the application vault and verify mTLS before resuming traffic. There is no
automatic PKI migration.

Upgrading replaces the account-wide Loop grant, the kubelet checkpoint grant
and the installer’s Secrets Officer grant. The checkpoint delete lock blocks
removing the old kubelet grant: apply `sandbox_checkpoint_delete_lock = false`
with the original module version first, and restore it after the upgrade.
Allow for RBAC propagation. Verify
artifact and checkpoint read/write, TLS renewal and denied access to unrelated
containers before resuming traffic.

## Prerequisites

- The identity that runs Terraform can create role assignments, custom role
  definitions, and federated identity credentials.
- `kubelogin` is installed where Terraform runs (`az aks install-cli`).
- The Terraform runner can reach the sandbox cluster's API server. If you set
  `sandbox_service_api_authorized_ip_ranges`, include the runner's egress.
- The subscription has the `Microsoft.ContainerService` resource provider
  registered.
- The nodes subnet has an address for every worker. The managed default is the
  last quarter of the VNet. For a small VNet, lower `sandbox_worker_max_count`
  or set `sandbox_service_nodes_subnet_cidr`.
- The worker size has quota in the region. Workers need nested virtualization
  and local NVMe disks, so `sandbox_worker_vm_size` accepts only Ddsv6, Dldsv6,
  Edsv6, and Lsv3 sizes. The default is `Standard_D16ds_v6`.
- When you bring your own VNet, set `sandbox_service_existing_vnet_cidrs`,
  `sandbox_service_nodes_subnet_cidr` and `sandbox_service_loop_egress_gateway_ip`.
  For a caller-managed Loop Runtime identity, set
  `create_loop_runtime_identity = false` and provide both
  `sandbox_loop_runtime_principal_id` and `sandbox_loop_runtime_client_id`.
  Use this mode for an external application cluster or for an identity created
  in the same Terraform apply. Configure its federation and blob permissions
  separately. Existing configurations with plan-known IDs may omit the switch.

## What it creates

| Resource | File |
| --- | --- |
| AKS cluster with Entra ID and Azure RBAC, local accounts disabled, a public API server limited by `api_authorized_ip_ranges`, a one-node system pool, and an autoscaled worker pool | `main.tf` |
| Worker subnet, application security groups, and one NSG that allows only the cluster, the data plane, and the internet | `network.tf` |
| Private DNS zone for the sandbox endpoint, with external-dns on Workload Identity | `main.tf`, `identity.tf` |
| Private, zone-redundant checkpoint storage account with a customer-managed key, lifecycle expiry, and a delete lock | `storage.tf` |
| Dedicated private sandbox TLS vault, installer identity and Job | `pki.tf`, `bootstrap.tf` |

## How the installer works

`kubernetes_job_v1.install` runs `installer/installer.py` on the system node
(`braintrust.io/workload=sandbox-system`, amd64) in the
`braintrust-sandbox-installer` namespace. The image is the Azure CLI, pinned by
digest in `installer/VERSIONS.json`. The Job's Kubernetes service account
`sandbox-installer` signs in as the installer managed identity through Workload
Identity. The Job mounts no service account token, and reaches the API server
through the in-cluster `kubernetes.default.svc` with an Entra ID token. The
script:

1. Creates or reuses the sandbox TLS root and server certificates in Key Vault,
   and writes the client certificate, key, and server CA as separate secrets
   that Loop Runtime mounts.
2. Downloads the chart that Terraform selected for
   `sandbox_service_version_tag` from the Braintrust release manifest, and
   verifies its digest.
3. Runs `helm upgrade --install --wait --atomic`. A Helm post-renderer prepares
   the worker NVMe disks and configures external-dns for Azure Private DNS.

The installer allows 40 minutes for Helm. After a successful Helm operation,
workers get a fresh 40-minute readiness window. If Helm fails, its atomic
rollback can instead use a second 40-minute window. Helm renews its Entra
credential during long operations. The Job deadline is two hours and the
Terraform timeout is 130 minutes.

The Job runs once. Terraform waits for it, and a failed Job fails the apply
and blocks the `endpoint` and Key Vault secret outputs. The installer prints
the Helm error. Read its logs with:

```bash
kubectl logs -n braintrust-sandbox-installer job/<cluster-name>-install-<token>
```

The `installer_execution_token` output gives the suffix. After you fix the
cause, apply again: Terraform replaces a failed Job. To rerun a successful
install without other changes:

```bash
terraform apply -replace='module.sandbox_service[0].terraform_data.installer_run'
```

The Job uses the cluster's existing egress: the outbound load balancer to Entra
ID, `get.helm.sh`, the release chart, and the API server, and the private
endpoints for Key Vault.

## Removing the Sandbox Service

Stop accepting new Loop sessions. Leave `enable_loop_runtime = true`,
set `sandbox_service_drain = true` and apply. This reruns the installer in
delete mode to drain workers and uninstall the worker chart. Wait for success
before removing anything. A failed drain must be retried. The resulting Helm
overlay disables Loop Runtime. Apply it on the application cluster.

Leave both flags true to retain the infrastructure, checkpoints and keys.
To resume, clear only the drain flag, apply and refresh the Helm overlay.
Drain only a service that has been installed. A direct destroy bypasses the
drain. Proceed below only for permanent removal after confirming that
checkpoints are no longer needed.

While `enable_loop_runtime` is still true, destroy the installer namespace
first. That removes its service account, ConfigMap, and Job. Once the service
is off, the provider has no host, so Terraform could not delete them:

```bash
terraform destroy -target='module.braintrust.module.sandbox_service[0].kubernetes_namespace_v1.installer'
```

Use your module's address in place of `module.braintrust`. Then set
both flags to false, inspect the deletion plan and apply. Keep the Kubernetes
provider mapping until Terraform has removed all installer objects. The PKI
vault is deleted with its secrets and stays recoverable for seven days.

## Checkpoint storage

Workers store sandbox checkpoints in the `sandbox-filesystems` container and
authenticate with the kubelet identity, which must stay the only identity on
the worker scale sets. Checkpoints expire after `checkpoint_retention_days`.

The storage account has a `CanNotDelete` lock that blocks deletion outside
Terraform. `terraform destroy`, or setting `enable_loop_runtime = false`,
removes the lock and then deletes the account and its checkpoints.

Azure applies the lock to everything under the account, including the
container, the lifecycle policy, the private endpoint connection and role
assignments scoped there. A change that replaces one of them fails with
`ScopeLocked`. The lock does not stop deletion of individual blobs. Apply
`sandbox_checkpoint_delete_lock = false` first, make the change, then restore
the lock.

## Upgrades

Node image upgrades are disabled on this cluster, because reimaging a worker
stops the sandboxes on it. To change the worker size, change
`sandbox_worker_vm_size`. Terraform creates the new pool before it deletes the
old one.

To upgrade Kubernetes, set `sandbox_service_kubernetes_version`. Terraform
upgrades the control plane and the system node, then replaces the worker pool
the same way. AKS does not skip minor versions, so move one minor version per
apply. Setting the variable for the first time replaces the worker pool even
when the version does not change.

Left unset, the cluster starts on the AKS default version and Terraform never
changes it. AKS can still change it: from June 2027, a cluster that is still on
an unsupported version 60 days after that version's end of life is upgraded by
the platform, control plane and node pools, regardless of the upgrade channel
or maintenance windows. That upgrade reimages workers in place and stops the
sandboxes on them, as `az aks upgrade` does. Advance the version through this
variable before each version reaches end of life, and do not upgrade the worker
pool outside Terraform.

To move to a new Braintrust release, change `sandbox_service_version_tag`,
apply, then apply the regenerated `loop_runtime_helm_values` overlay so the
runtime follows the workers. The overlay overrides the Helm chart's
`loopRuntime.image.tag`, so a chart upgrade alone does not move Loop Runtime.
Keep `sandbox_service_version_tag` on the same release as the chart's API and
Brainstore images, and update it with each chart upgrade.

## License source and rotation

The installer reads the same Brainstore license used by application CSI from the
application vault before changing PKI or installing the worker chart. A missing,
empty or placeholder value fails the Job. The installer has read access only on
that secret; it does not write licenses. License values stay out of Terraform
state and Helm values on the customer-owned path.

After changing the license in Key Vault, change `brainstore_license_key_revision`
on the parent module (or `license_key_revision` on this child) and apply. The
installer copies the latest value to `sandbox-telemetry` and includes the resolved
Key Vault version ID with TLS in the chart's worker revision. The existing worker
controller drains and replaces OnDelete workers. An unchanged version does not
cause a new worker revision after adoption. The first upgrade from the earlier
TLS-only revision triggers one controlled worker rollout. There is no background
license watcher. Refresh the
application consumers separately, as described in [licensing](../../docs/licensing.md).
