# Sandbox Service (Azure) — scaffold

> **Status: scaffold.** The Terraform validates, but the installer
> (`installer/installer.py`) is a stub and several chart features need
> confirming on AKS. Search for `TODO` before enabling it anywhere real.

This module is the Azure counterpart of the AWS v8 `modules/sandbox-service`
(Firecracker on EKS) in `terraform-aws-braintrust-data-plane`, and of the GKE
isolated workers in `terraform-google-braintrust-data-plane`. It deploys a
dedicated private AKS cluster of Firecracker workers for Loop sandboxes, in
dedicated subnets of the main data-plane VNet.

Enable it from the root module:

```hcl
create_sandbox_service      = true
sandbox_service_version_tag = "v2.26.0" # same release as the Loop Runtime image
```

## AWS → Azure mapping

| AWS (EKS) | Azure (this module) | File |
| --- | --- | --- |
| Private EKS cluster, API auth mode, no public endpoint | Private AKS cluster, Entra ID + Azure RBAC, local accounts disabled | `main.tf` |
| `t3.medium` system node group (1 node) | Default node pool `system` (1 node) | `main.tf` |
| `c8id.*` worker node group, nested virtualization, local NVMe, label + taint, create-before-destroy | `sbx<hash>` user pool on a nested-virt `*d*_v5` size, same label + taint, create-before-destroy via `random_id` | `main.tf` |
| Cluster Autoscaler in the chart | AKS built-in autoscaler (`nodeAutoscaler.enabled = false`) | `main.tf` |
| Three dedicated private subnets | One zone-spanning node subnet + a delegated installer subnet | `network.tf` |
| System/worker security groups | Application security groups + one NSG | `network.tf` |
| Public IPv4 prefix lists | `Internet` service tag | `network.tf` |
| Route 53 private zone + external-dns (`aws`) | Private DNS zone + external-dns (`azure-private-dns`) | `main.tf`, `identity.tf` |
| Pod Identity roles (dns, autoscaler, filesystems) | Workload Identity managed identities + federated credentials | `identity.tf` |
| `braintrust:sandbox-worker-node-readers` group for Loop | Custom Azure RBAC role with `nodes/read` only | `identity.tf` |
| S3 checkpoint bucket, prefix-scoped role | Private storage account + `sandbox-filesystems` container, container-scoped role, lifecycle expiry | `storage.tf` |
| Secrets Manager TLS secrets + private endpoint | Key Vault secrets (values owned by the installer) on the existing Key Vault private endpoint | `bootstrap.tf` |
| TLS + release Lambdas, `aws_lambda_invocation` (CRUD) | Container Apps job in the VNet, `azapi_resource_action` start on apply and destroy | `bootstrap.tf` |
| Private NLB for Loop's forward proxy (TCP 4002) | Static IP for an internal LoadBalancer Service in the main cluster (Helm-owned) | `egress.tf` |

## Open items (TODOs)

1. **Installer.** Port the AWS `installer.py` into `installer/installer.py`
   (TLS generation into Key Vault, Helm install/drain/uninstall) and pin the
   job image in `installer/VERSIONS.json`.
2. **Wait for the installer.** `azapi_resource_action` returns when the
   execution is queued. Add polling like the GCP `data "http" "ready"` check;
   until then `check "installer_succeeded"` only warns.
3. **Chart on AKS.** Confirm the chart prepares the local disk at
   `/var/lib/braintrust-sandboxes`, `/dev/kvm` and `kernel.io_uring_disabled`
   (AWS does this in EC2 user data), supports Workload Identity labels and
   annotations for external-dns and `sandbox-service`, and supports Azure Blob
   checkpoint stores (`az://` is a placeholder).
4. **Worker sizes.** Confirm which Azure sizes support nested virtualization
   with local disk; the variable validation is a first guess.
5. **Loop egress gateway.** Add the internal LoadBalancer Service for Loop's
   port 4002 proxy to the main `braintrust` Helm chart, using
   `loop_egress_gateway_ip`, and open 4002 from the sandbox node subnet in the
   services NSG.
6. **Loop identity.** The root defaults Loop Runtime to the shared Braintrust
   workload identity, which already has vault-wide `Key Vault Secrets User`.
   A dedicated Loop identity would let the client-bundle grant here be its only
   Key Vault access, as on AWS.
7. **Checkpoint storage.** Add a customer-managed key and decide on deletion
   safety and the shared base-image prefix that should not expire.
8. **Pinned release source.** The release template is read from the
   `braintrust-cf-us-east-1` bucket, as the GCP module's chart is.
