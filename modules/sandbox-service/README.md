# Sandbox Service (Azure)

This module deploys the Loop sandbox workers: a dedicated AKS cluster of
Firecracker workers, in a dedicated subnet of the main data-plane VNet. It is
the Azure counterpart of the AWS `modules/sandbox-service` (Firecracker on EKS)
and of the GKE isolated workers.

## Enable it

In the root module:

```hcl
create_sandbox_service      = true
sandbox_service_version_tag = "v2.26.0" # same release as the Loop Runtime image
```

`terraform apply` creates the cluster, installs the Sandbox Service chart, and
waits until the workers are ready. Then merge the `loop_runtime_helm_values`
output into the values of the main `braintrust` Helm chart (`cloud: azure`):

```bash
terraform output -json loop_runtime_helm_values > loop-runtime-values.yaml
helm upgrade braintrust oci://public.ecr.aws/braintrust/helm/braintrust \
  --namespace braintrust --values helm-values.yaml --values loop-runtime-values.yaml
```

The output sets the Loop Runtime workload identity, the sandbox endpoint and
image, the Key Vault secrets that hold the sandbox client certificate, and the
internal load balancer address of Loop's Git forward proxy.

## Kubernetes provider

The installer is a Kubernetes Job on the sandbox cluster. The root module
creates it with the `kubernetes.sandbox_service` provider. Every caller passes
that provider, even without the Sandbox Service; it is unused unless
`create_sandbox_service` is true. Configure it from the
`sandbox_service_kubernetes` output:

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
    azurerm                    = azurerm
    kubernetes.sandbox_service = kubernetes.sandbox_service
  }
}
```

Do not pass a provider for the main cluster: the Job must run on the sandbox
cluster.

The cluster API server accepts Entra ID tokens only. `kubelogin` renews the
token, because an apply can create the cluster and then wait up to 50 minutes
for the installer Job; a fixed token can expire and fail the apply with
`401 Unauthorized`. With `--login azurecli`, Terraform and `kubelogin` must use
the same Azure CLI sign-in. For a service principal or managed identity runner,
use the matching `kubelogin` login mode (`spn`, `msi` or `workloadidentity`).

The module grants the identity that runs Terraform
`Azure Kubernetes Service RBAC Cluster Admin` on the sandbox cluster, and waits
three minutes for the grant to reach the API server. Azure subscription roles
such as Owner give no Kubernetes access on a cluster with Azure RBAC. Set
`sandbox_service_grant_terraform_cluster_admin = false` if another tool grants
it before the apply.

## Prerequisites

- The identity that runs Terraform can create role assignments, custom role
  definitions, and federated identity credentials.
- `kubelogin` is installed where Terraform runs (`az aks install-cli`).
- The Terraform runner can reach the sandbox cluster's API server. If you set
  `sandbox_service_api_authorized_ip_ranges`, include the runner's egress.
- The subscription has the `Microsoft.ContainerService` resource provider
  registered.
- The worker size has quota in the region. Workers need nested virtualization
  and local NVMe disks, so `sandbox_worker_vm_size` accepts only Ddsv6, Dldsv6,
  Edsv6, and Lsv3 sizes. The default is `Standard_D16ds_v6`.
- When you bring your own VNet, set `sandbox_service_existing_vnet_cidrs`,
  `sandbox_service_nodes_subnet_cidr`, and `sandbox_loop_runtime_principal_id`
  if Terraform does not create the main AKS cluster.

## What it creates

| Resource | File |
| --- | --- |
| AKS cluster with Entra ID and Azure RBAC, local accounts disabled, a public API server limited by `api_authorized_ip_ranges`, a one-node system pool, and an autoscaled worker pool | `main.tf` |
| Worker subnet, application security groups, and one NSG that allows only the cluster, the data plane, and the internet | `network.tf` |
| Private DNS zone for the sandbox endpoint, with external-dns on Workload Identity | `main.tf`, `identity.tf` |
| Private, zone-redundant checkpoint storage account with a customer-managed key, lifecycle expiry, and a delete lock | `storage.tf` |
| Sandbox TLS secrets in the data-plane Key Vault, the installer identity, and the installer Job | `bootstrap.tf` |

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
2. Reads the chart and values for `sandbox_service_version_tag` from the
   Braintrust release manifest.
3. Runs `helm upgrade --install --wait --atomic`. A Helm post-renderer prepares
   the worker NVMe disks and configures external-dns for Azure Private DNS.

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

Terraform no longer drains the workers on destroy. Before removing the
service, make sure no sandboxes are active; the `delete` mode of
`installer/installer.py` drains the workers and uninstalls the release.

While `create_sandbox_service` is still true, destroy the installer namespace
first. That removes its service account, ConfigMap, and Job. Once the service
is off, the provider has no host, so Terraform could not delete them:

```bash
terraform destroy -target='module.braintrust.module.sandbox_service[0].kubernetes_namespace_v1.installer'
```

Use your module's address in place of `module.braintrust`. Then set
`create_sandbox_service = false` and apply.

## Checkpoint storage

Workers store sandbox checkpoints in the `sandbox-filesystems` container and
authenticate with the kubelet identity, which must stay the only identity on
the worker scale sets. Checkpoints expire after `checkpoint_retention_days`.

The storage account has a `CanNotDelete` lock that blocks deletion outside
Terraform. `terraform destroy`, or setting `create_sandbox_service = false`,
removes the lock and then deletes the account and its checkpoints.

## Upgrades

Node image upgrades are disabled on this cluster, because reimaging a worker
stops the sandboxes on it. To change the worker size, change
`sandbox_worker_vm_size`. Terraform creates the new pool before it deletes the
old one.
