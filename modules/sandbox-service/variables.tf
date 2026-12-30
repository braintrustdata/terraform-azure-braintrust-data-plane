variable "deployment_name" {
  type        = string
  description = "Deployment name used for resource names and tags."
}

variable "version_tag" {
  nullable    = false
  type        = string
  description = "Published Braintrust release tag shared with Loop Runtime. Selects the worker image, guest image and chart together."
}

variable "location" {
  type        = string
  description = "Azure region for all Sandbox Service resources."
}

variable "resource_group_name" {
  type        = string
  description = "Resource group for Sandbox Service resources."
}

variable "resource_group_id" {
  type        = string
  description = "ID of the resource group for Sandbox Service resources."
}

variable "vnet_id" {
  type        = string
  description = "Main data-plane VNet. Sandbox subnets are created in it."
}

variable "vnet_name" {
  type        = string
  description = "Name of the main data-plane VNet."
}

variable "vnet_resource_group_name" {
  type        = string
  description = "Resource group of the main data-plane VNet, if different from resource_group_name."
  default     = null
}

variable "nodes_subnet_cidr" {
  nullable    = false
  type        = string
  description = "Dedicated CIDR for Sandbox Service nodes. Must be inside the VNet address space and unused, and hold worker_max_count plus the system node and upgrade surge."
}

variable "pod_cidr" {
  type        = string
  nullable    = false
  description = "Azure CNI Overlay pod CIDR for the sandbox cluster. Each node takes a /24, so it must hold worker_max_count plus the system node and upgrade surge. Must not overlap the VNet, service_cidr, or any peered network."
  default     = "10.248.0.0/14"
}

variable "service_cidr" {
  type        = string
  description = "Kubernetes service CIDR for the sandbox cluster. Must not overlap the VNet or pod_cidr."
  default     = "10.245.0.0/16"
}

variable "data_plane_subnet_cidrs" {
  nullable    = false
  type        = list(string)
  description = "Main application subnets (AKS services subnet). Loop Runtime connects from these to workers on 9400."

  validation {
    condition     = length(var.data_plane_subnet_cidrs) > 0 && alltrue([for cidr in var.data_plane_subnet_cidrs : can(cidrhost(cidr, 0))])
    error_message = "Supply the data-plane subnet CIDRs (sandbox_service_existing_vnet_cidrs when using existing_vnet)."
  }
}

variable "private_endpoint_subnet_id" {
  type        = string
  description = "Subnet for the checkpoint storage private endpoint."
}

variable "private_endpoint_subnet_cidr" {
  nullable    = false
  type        = string
  description = "CIDR of private_endpoint_subnet_id. Nodes, including the installer Job, reach Key Vault and checkpoint storage there on 443."
}

variable "blob_private_dns_zone_id" {
  type        = string
  description = "privatelink.blob.core.windows.net zone linked to the VNet, used for the checkpoint storage private endpoint."
}

variable "loop_egress_gateway_ip" {
  nullable    = false
  type        = string
  description = "Static private IP of Loop's forward-proxy internal load balancer (TCP 4002) in the data-plane subnet. The Helm chart for the main cluster must request this IP."
}

variable "worker_vm_size" {
  type        = string
  description = "Worker VM size. Must be an Intel size that supports nested virtualization and has local (temporary) NVMe disks, which node preparation formats as XFS."
  default     = "Standard_D16ds_v6"

  # Ddsv6/Edsv6 and Lsv3 expose raw local NVMe and support nested
  # virtualization. Ddsv5 is excluded: its SCSI temp disk arrives formatted
  # as ext4 at /mnt. AMD sizes are excluded until KVM support is confirmed.
  validation {
    condition     = can(regex("^Standard_(D[0-9]+l?ds_v6|E[0-9]+ds_v6|L[0-9]+s_v3)$", var.worker_vm_size))
    error_message = "Use a Ddsv6, Dldsv6, Edsv6 or Lsv3 size, for example Standard_D16ds_v6."
  }
}

variable "worker_min_count" {
  type        = number
  description = "Minimum worker nodes."
  default     = 1
}

variable "worker_max_count" {
  type        = number
  description = "Maximum worker nodes."
  default     = 400
}

variable "system_vm_size" {
  type        = string
  description = "VM size for the single system node (cluster DNS, controller, external-dns, installer Job). Must be amd64, because the installer's Helm binary is."
  default     = "Standard_D2s_v5"
}

variable "kubernetes_version" {
  type        = string
  description = "AKS Kubernetes version. Changing it replaces the worker pool."
  default     = null
}

variable "key_vault_id" {
  type        = string
  description = "Application Key Vault holding the deployment license and checkpoint encryption key."
}

variable "license_key_revision" {
  type        = string
  default     = ""
  nullable    = false
  description = "Non-secret rotation marker. Change it after updating the license to rerun the installer. Workers roll when the resolved Key Vault version changes."
}

variable "brainstore_license_key_secret_id" {
  type        = string
  description = "Versionless Key Vault secret ID of the deployment license. Read by the installer at runtime for worker telemetry."
}

variable "loop_runtime_principal_id" {
  nullable    = false
  type        = string
  description = "Object ID of the managed identity Loop Runtime uses in the main AKS cluster. Receives read access to the three client TLS secrets only."
}

variable "operator_principal_ids" {
  type        = list(string)
  description = "Optional Entra principals granted cluster admin on the sandbox cluster. IDs must be known at plan time. Exclude terraform_principal_id when its separate admin grant is enabled."
  default     = []

  validation {
    condition     = !var.grant_terraform_cluster_admin || !contains([for id in var.operator_principal_ids : lower(id)], try(lower(var.terraform_principal_id), ""))
    error_message = "Exclude terraform_principal_id from operator_principal_ids when grant_terraform_cluster_admin is true. Its separate assignment already grants admin."
  }
}

variable "checkpoint_retention_days" {
  type        = number
  description = "Days to keep filesystem checkpoints."
  default     = 14
}

variable "monitoring_telemetry" {
  type        = string
  default     = "status,metrics,usage,traces,logs"
  description = "Value for BRAINSTORE_CONTROL_PLANE_TELEMETRY."
}

variable "internal_observability_enabled" {
  type        = bool
  default     = false
  description = "Whether internal observability delivery is enabled."
}

variable "internal_observability_env_name" {
  type        = string
  default     = ""
  description = "Environment label for internal observability."
}

variable "custom_tags" {
  type        = map(string)
  description = "Additional Azure resource tags."
  default     = {}
}

variable "checkpoint_delete_lock" {
  type        = bool
  description = "Put a CanNotDelete lock on the checkpoint storage account. The lock blocks deletion outside Terraform; destroying the module removes the lock and then the account."
  default     = true
}

variable "api_authorized_ip_ranges" {
  type        = list(string)
  description = "CIDRs allowed to reach the sandbox cluster's API server, which accepts Entra ID tokens only. Include the Terraform runner's egress. Empty allows any address. AKS also allows the cluster's own outbound IP."
  default     = []
  nullable    = false
}

variable "grant_terraform_cluster_admin" {
  description = "Grant sandbox AKS Cluster Admin to terraform_principal_id. Otherwise supply runner access through operator_principal_ids or separately managed grants."
  type        = bool
  default     = false
  nullable    = false
}

variable "terraform_principal_id" {
  description = "Pinned Entra object ID for the optional Terraform admin grant. Keep this value identical across CI and developer applies."
  type        = string
  default     = null

  validation {
    condition     = !var.grant_terraform_cluster_admin || try(trimspace(var.terraform_principal_id) != "", false)
    error_message = "Set terraform_principal_id explicitly when grant_terraform_cluster_admin is true."
  }
}

variable "vault_private_dns_zone_id" {
  type        = string
  nullable    = false
  description = "Existing Key Vault private DNS zone linked to the deployment VNet."
}

variable "drain" {
  type        = bool
  default     = false
  nullable    = false
  description = "Run the installer in delete mode without removing the cluster or checkpoint infrastructure."
}
