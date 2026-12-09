# Sandbox Service (Azure)

This module deploys the Loop sandbox workers: a dedicated private AKS cluster
of Firecracker workers, in dedicated subnets of the main data-plane VNet. It is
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

## Prerequisites

- The identity that runs Terraform can create role assignments, custom role
  definitions, and federated identity credentials.
- The subscription has the `Microsoft.ContainerInstance` and
  `Microsoft.ContainerService` resource providers registered. The installer
  runs as an Azure deployment script, which uses Container Instances.
- The worker size has quota in the region. Workers need nested virtualization
  and local NVMe disks, so `sandbox_worker_vm_size` accepts only Ddsv6, Dldsv6,
  Edsv6, and Lsv3 sizes. The default is `Standard_D16ds_v6`.
- When you bring your own VNet, set `sandbox_service_existing_vnet_cidrs`,
  `sandbox_service_nodes_subnet_cidr`, `sandbox_service_installer_subnet_cidr`,
  and `sandbox_loop_runtime_principal_id` if Terraform does not create the
  main AKS cluster.

## What it creates

| Resource | File |
| --- | --- |
| Private AKS cluster with Entra ID and Azure RBAC, local accounts disabled, a one-node system pool, and an autoscaled worker pool | `main.tf` |
| Worker and installer subnets, application security groups, and one NSG that allows only the cluster, the data plane, and the internet | `network.tf` |
| Private DNS zone for the sandbox endpoint, with external-dns on Workload Identity | `main.tf`, `identity.tf` |
| Private, zone-redundant checkpoint storage account with a customer-managed key, lifecycle expiry, and a delete lock | `storage.tf` |
| Sandbox TLS secrets in the data-plane Key Vault, and the installer | `bootstrap.tf` |

## How the installer works

`azapi_resource.install` runs `installer/installer.py` as an Azure deployment
script in the installer subnet. The script:

1. Creates or reuses the sandbox TLS root and server certificates in Key Vault,
   and writes the client certificate, key, and server CA as separate secrets
   that Loop Runtime mounts.
2. Reads the chart and values for `sandbox_service_version_tag` from the
   Braintrust release manifest.
3. Runs `helm upgrade --install --wait --atomic` against the private cluster.
   A Helm post-renderer prepares the worker NVMe disks and configures
   external-dns for Azure Private DNS.

Terraform waits for the script to finish. A failed install fails the apply.

To rerun the installer without other changes:

```bash
terraform apply -replace='module.sandbox_service[0].terraform_data.installer_run'
```

On destroy, an uninstall script drains the workers and removes the Helm release
before Terraform deletes the cluster.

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
