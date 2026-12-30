variable "braintrust_org_name" {
  type        = string
  description = "The name of your organization in Braintrust (e.g. acme.com)"
}

variable "deployment_name" {
  type        = string
  default     = "braintrust"
  description = "Name of this Braintrust deployment. Will be included in tags and prefixes in resources names. Lowercase letter, numbers, and hyphens only. If you want multiple deployments in your same Azure subscription, use a unique name for each deployment."
  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.deployment_name))
    error_message = "The deployment_name must contain only lowercase letters, numbers and hyphens in order to be compatible with Azure resource naming restrictions."
  }
  validation {
    condition     = length(var.deployment_name) <= 18
    error_message = "The deployment_name must be 18 characters or less."
  }
}

variable "location" {
  type        = string
  description = "Azure region to deploy resources to"
}

variable "existing_resource_group_name" {
  description = "Use an existing resource group instead of creating a new one."

  type    = string
  default = ""
  validation {
    condition     = var.existing_resource_group_name == "" || !can(regex("/", var.existing_resource_group_name))
    error_message = "The existing_resource_group_name must be a resource group name, not a resource group ID. Please provide only the name (e.g., 'my-resource-group'), not the full path (e.g., '/subscriptions/.../resourceGroups/...')."
  }
}

variable "custom_tags" {
  type        = map(string)
  description = "Additional tags to apply to all resources. These will be merged with the BraintrustDeploymentName tag."
  default     = {}
}

variable "key_vault_id" {
  description = "Existing Key Vault ID to use for encrypting resources. If not provided, a new Key Vault will be created. DO NOT change this after deployment."
  type        = string
  default     = null
}

variable "grant_terraform_key_vault_administrator" {
  description = "Opt in to granting terraform_key_vault_administrator_principal_id Key Vault Administrator on the module-created application vault. Otherwise provision key and secret permissions separately."
  type        = bool
  default     = false
  nullable    = false
}

variable "terraform_key_vault_administrator_principal_id" {
  description = "Pinned Entra object ID for the optional application vault admin grant. Required with grant_terraform_key_vault_administrator on a module-created vault. Keep identical across CI and developer applies."
  type        = string
  default     = null

  validation {
    condition     = !var.grant_terraform_key_vault_administrator || var.key_vault_id != null || try(trimspace(var.terraform_key_vault_administrator_principal_id) != "", false)
    error_message = "Set terraform_key_vault_administrator_principal_id explicitly when grant_terraform_key_vault_administrator is true."
  }
}

variable "brainstore_license_key" {
  type        = string
  default     = null
  sensitive   = true
  description = "Initial value for the module-managed Brainstore license secret. Alternatively, set existing_brainstore_license_key_secret_name. Inline values enter Terraform state. Later value changes are ignored. Rotate directly in Key Vault."

  validation {
    condition = var.existing_brainstore_license_key_secret_name != null ? var.brainstore_license_key == null : (
      var.brainstore_license_key != null && (!var.enable_loop_runtime || var.sandbox_service_drain || try(trimspace(var.brainstore_license_key) != "", false))
    )
    error_message = "Choose an existing license secret or supply brainstore_license_key. Installing Loop requires a nonempty inline license unless referencing an existing secret."
  }
}

variable "existing_brainstore_license_key_secret_name" {
  type        = string
  default     = null
  description = "Customer-owned license secret in key_vault_id, populated before infrastructure apply. Terraform references its name without reading, creating or deleting its value. Used by both Brainstore CSI and the Loop installer."

  validation {
    condition = var.existing_brainstore_license_key_secret_name == null || (
      var.key_vault_id != null && can(regex("^[A-Za-z0-9-]{1,127}$", var.existing_brainstore_license_key_secret_name))
    )
    error_message = "An existing license secret requires a vault ARM resource ID in key_vault_id and a valid Key Vault secret name (1–127 letters, digits or hyphens)."
  }
  validation {
    condition = !contains([
      "function-secret-key", "postgres-password", "postgres-connection-string",
      "redis-password", "redis-connection-string", "azure-storage-connection-string",
    ], try(lower(var.existing_brainstore_license_key_secret_name), ""))
    error_message = "The license secret name must differ from the other application secrets managed by this module."
  }
}

variable "brainstore_license_key_revision" {
  type        = string
  default     = ""
  nullable    = false
  description = "Non-secret rotation marker, normally the Key Vault secret version. Change this after a license update to rerun the Loop installer and roll workers safely. Does not update the Key Vault value or restart application pods."
}

## NETWORKING
variable "existing_vnet" {
  type = object({
    id                                         = string
    name                                       = string
    services_subnet_id                         = string
    private_endpoint_subnet_id                 = string
    private_endpoint_network_security_group_id = string
    address_space                              = string
  })
  default = {
    id                                         = ""
    name                                       = ""
    services_subnet_id                         = ""
    private_endpoint_subnet_id                 = ""
    private_endpoint_network_security_group_id = ""
    address_space                              = ""
  }
}

variable "vnet_address_space_cidr" {
  type        = string
  description = "Address space for the VNet"
  default     = "10.175.0.0/20" # 4096 IP addresses
}

variable "services_subnet_cidr" {
  description = "CIDR block for the services subnet. Leave blank to auto-calculate one."
  type        = string
  default     = null
}

variable "private_endpoint_subnet_cidr" {
  description = "CIDR block for the private endpoint subnet. Leave blank to auto-calculate one."
  type        = string
  default     = null
}

variable "existing_postgres_private_dns_zone_id" {
  description = "Advanced: Use an existing private dns zone id for postgres private endpoint. Only needed if you want to deploy two data planes into the same VNet."
  type        = string
  default     = ""
}

variable "existing_blob_private_dns_zone_id" {
  description = "Advanced: Use an existing private dns zone id for blob storage private endpoint. Only needed if you want to deploy two data planes into the same VNet."
  type        = string
  default     = ""
}

variable "existing_redis_private_dns_zone_id" {
  description = "Advanced: Use an existing private dns zone id for redis private endpoint. Only needed if you want to deploy two data planes into the same VNet."
  type        = string
  default     = ""
}

## AKS
variable "create_aks_cluster" {
  description = "Create an AKS cluster"
  type        = bool
  ## This should be made default on in a future release
  default = false
}

variable "aks_authentication" {
  description = "Managed Entra authentication for module-created AKS. Null preserves legacy authentication; a non-null object defaults to Azure RBAC with local accounts disabled."
  type = object({
    tenant_id              = optional(string)
    azure_rbac_enabled     = optional(bool, true)
    admin_group_object_ids = optional(set(string), [])
    local_account_disabled = optional(bool, true)
  })
  default = null

  validation {
    condition = var.aks_authentication == null ? true : (
      var.aks_authentication.tenant_id == null ? true : can(regex(
        "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$",
        var.aks_authentication.tenant_id
      ))
    )
    error_message = "aks_authentication.tenant_id must be a tenant UUID or null to use the subscription tenant."
  }

  validation {
    condition = var.aks_authentication == null ? true : alltrue([
      for id in var.aks_authentication.admin_group_object_ids : can(regex(
        "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", id
      ))
    ])
    error_message = "aks_authentication.admin_group_object_ids must contain Entra group object UUIDs."
  }

  validation {
    condition     = var.aks_authentication == null || var.create_aks_cluster
    error_message = "aks_authentication requires create_aks_cluster = true. Configure authentication on an externally managed cluster separately."
  }
}

variable "aks_system_pool_vm_size" {
  description = "VM size for the system nodes"
  type        = string
  default     = "Standard_D2as_v6"
}

variable "aks_brainstore_pool_vm_size" {
  description = "VM size for the brainstore node pool. Must be a SKU with a temporary local storage SSD."
  type        = string
  default     = "Standard_D32ds_v6"
}

variable "aks_brainstore_pool_max_count" {
  description = "Maximum number of nodes in the brainstore pool"
  type        = number
  default     = 10
}

variable "aks_brainstore_pool_min_count" {
  description = "Minimum number of nodes in the brainstore pool"
  type        = number
  default     = 2
}

variable "aks_services_pool_vm_size" {
  description = "VM size for the services node pool. Must be a SKU with a temporary local storage SSD."
  type        = string
  default     = "Standard_D16s_v6"
}

variable "aks_services_pool_max_count" {
  description = "Maximum number of nodes in the services pool"
  type        = number
  default     = 10
}

variable "aks_services_pool_min_count" {
  description = "Minimum number of nodes in the services pool"
  type        = number
  default     = 2
}

## Database
variable "postgres_sku_name" {
  description = "SKU name for the Azure Database for PostgreSQL instance."
  type        = string
  default     = "MO_Standard_E2ds_v5"
}

variable "postgres_storage_mb" {
  description = "Storage size (in MB) for the Azure Database for PostgreSQL instance."
  type        = number
  default     = 131072
}

variable "postgres_storage_tier" {
  description = "Storage tier for the Azure Database for PostgreSQL instance."
  type        = string
  default     = "P20"
}

variable "postgres_version" {
  description = "PostgreSQL engine version for the Azure Database for PostgreSQL instance."
  type        = string
  default     = "15"
}

## Redis
variable "redis_sku_name" {
  description = "SKU name for the Azure Cache for Redis instance"
  type        = string
  default     = "Standard"
}

variable "redis_family" {
  description = "Family for the Azure Cache for Redis instance"
  type        = string
  default     = "C"
}

variable "redis_capacity" {
  description = "Capacity for the Azure Cache for Redis instance"
  type        = number
  default     = 1
}

variable "redis_version" {
  description = "Redis engine version"
  type        = string
  default     = "6"
}

## Storage
variable "create_storage_container" {
  description = "Create the application blob containers. Disable if CI cannot reach storage APIs. When managing containers separately with Loop enabled, grant Loop Runtime blob access to brainstore and code-bundles."
  type        = bool
  default     = true
}

## Front Door
variable "enable_front_door" {
  description = "Enable Azure Front Door with Private Link connectivity to the API workload. This must be done after the AKS cluster is created and the Helm chartis deployed."
  type        = bool
  default     = false
}

variable "front_door_api_backend_address" {
  description = "IP address or hostname of the API backend workload (required if enable_front_door is true). This should be the IP address of the internal load balancer generated by AKS."
  type        = string
  default     = null
}

variable "front_door_api_backend_port" {
  description = "Port for the API backend workload"
  type        = number
  default     = 8000
}

variable "front_door_load_balancer_frontend_ip_config_id" {
  description = "Resource ID of the AKS internal load balancer frontend IP configuration (required if enable_front_door is true)."
  type        = string
  default     = null
}

## Sandbox Service (Loop sandboxes: Firecracker workers on a dedicated AKS cluster)
variable "enable_loop_runtime" {
  description = "Provision the Azure Loop sandbox infrastructure, install its workers and TLS, and expose ready Loop Runtime Helm values. Enabled by default; set false to opt out. Adds a dedicated AKS cluster, VM and storage costs. Deploy the application runtime separately with Helm. Map the module kubernetes provider to the sandbox cluster; see modules/sandbox-service/README.md."
  type        = bool
  default     = true
}

variable "sandbox_service_version_tag" {
  description = "Braintrust release tag (for example v2.26.0) selecting the Sandbox Service worker image, guest image and chart. Required when enable_loop_runtime is true. loop_runtime_helm_values sets the Loop Runtime image tag to the same release, overriding the Helm chart default, so keep it on the release of the chart's other images."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_loop_runtime || try(trimspace(var.sandbox_service_version_tag) != "", false)
    error_message = "Set sandbox_service_version_tag when enable_loop_runtime is true."
  }
}

variable "sandbox_service_nodes_subnet_cidr" {
  description = "Dedicated, unused CIDR in the VNet for Sandbox Service nodes. Defaults to the last quarter of the deployed address space for a managed VNet; required with existing_vnet. It must hold sandbox_worker_max_count nodes."
  type        = string
  default     = null
}

variable "sandbox_service_loop_egress_gateway_ip" {
  description = "Static private IP in the services subnet for Loop's internal forward-proxy load balancer (TCP 4002). Defaults to a high address of the managed services subnet; required with existing_vnet."
  type        = string
  default     = null
}

variable "sandbox_service_existing_vnet_cidrs" {
  description = "With existing_vnet: CIDRs of the services and private endpoint subnets."
  type = object({
    services_subnet_cidr         = string
    private_endpoint_subnet_cidr = string
  })
  default = null
}

variable "sandbox_worker_vm_size" {
  description = "Sandbox worker VM size: an Intel Ddsv6, Dldsv6, Edsv6 or Lsv3 size, which support nested virtualization and have local NVMe disks."
  type        = string
  default     = "Standard_D16ds_v6"
}

variable "sandbox_checkpoint_delete_lock" {
  description = "Put a CanNotDelete lock on the Sandbox Service checkpoint storage account. The lock blocks deletion outside Terraform; terraform destroy, or disabling enable_loop_runtime, removes the lock and then the account."
  type        = bool
  default     = true
}

variable "sandbox_service_pod_cidr" {
  description = "Azure CNI Overlay pod CIDR for the Sandbox Service cluster. Leave null for the module default (10.248.0.0/14). Must not overlap the VNet or any peered network."
  type        = string
  default     = null
}

variable "sandbox_service_kubernetes_version" {
  description = "Kubernetes version for the Sandbox Service cluster. Null starts on the AKS default and leaves the version unmanaged. AKS upgrades unsupported versions in place, which stops sandboxes, so set this and advance it one minor version at a time before each version's end of life. Changing it upgrades the control plane and system node, then replaces the worker pool: the new pool starts first and the controller drains the old one."
  type        = string
  default     = null
}

variable "sandbox_worker_max_count" {
  description = "Maximum number of Sandbox Service worker nodes."
  type        = number
  default     = 400
}

variable "sandbox_service_operator_principal_ids" {
  description = "Optional Entra principals granted cluster admin on the Sandbox Service cluster. IDs must be known at plan time. Exclude sandbox_service_terraform_principal_id when its separate admin grant is enabled."
  type        = list(string)
  default     = []

  validation {
    condition     = !var.enable_loop_runtime || !var.sandbox_service_grant_terraform_cluster_admin || !contains([for id in var.sandbox_service_operator_principal_ids : lower(id)], try(lower(var.sandbox_service_terraform_principal_id), ""))
    error_message = "Exclude sandbox_service_terraform_principal_id from sandbox_service_operator_principal_ids when sandbox_service_grant_terraform_cluster_admin is true. Its separate assignment already grants admin."
  }
}

variable "create_loop_runtime_identity" {
  description = "Create the Loop Runtime identity on module-managed AKS. Null selects automatically from plan-known sandbox_loop_runtime_principal_id. Set false when supplying identity IDs computed in the same Terraform apply, and manage their federation and blob permissions separately. True requires create_aks_cluster."
  type        = bool
  default     = null

  validation {
    condition     = !var.enable_loop_runtime || var.create_loop_runtime_identity != true || var.create_aks_cluster
    error_message = "create_loop_runtime_identity cannot be true when create_aks_cluster is false. The module federates the identity it creates with module-managed AKS only. Set it to false and supply a caller-managed identity."
  }
}

variable "sandbox_loop_runtime_principal_id" {
  description = "Object ID of a caller-managed Loop Runtime identity. Supply its federation and blob permissions separately. Set create_loop_runtime_identity=false if this ID is computed in the same Terraform apply. Omit both IDs to create a dedicated identity on managed AKS. Required with Sandbox Service when create_aks_cluster or create_loop_runtime_identity is false."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_loop_runtime || (var.create_aks_cluster && var.create_loop_runtime_identity != false) || try(trimspace(var.sandbox_loop_runtime_principal_id) != "", false)
    error_message = "Set sandbox_loop_runtime_principal_id when enable_loop_runtime is true and create_aks_cluster or create_loop_runtime_identity is false."
  }

  validation {
    condition     = !var.enable_loop_runtime || !var.create_aks_cluster || var.create_loop_runtime_identity != true || var.sandbox_loop_runtime_principal_id == null
    error_message = "Do not supply sandbox_loop_runtime_principal_id when create_loop_runtime_identity is true. Set it to false to use a caller-managed identity."
  }
}

variable "sandbox_loop_runtime_client_id" {
  description = "Client ID of the identity in sandbox_loop_runtime_principal_id, returned in loop_runtime_helm_values. Required with sandbox_loop_runtime_principal_id."
  type        = string
  default     = null

  validation {
    condition     = (var.sandbox_loop_runtime_principal_id == null) == (var.sandbox_loop_runtime_client_id == null)
    error_message = "Set sandbox_loop_runtime_client_id and sandbox_loop_runtime_principal_id together."
  }
}

variable "sandbox_service_api_authorized_ip_ranges" {
  description = "CIDRs allowed to reach the Sandbox Service cluster's API server, which accepts Entra ID tokens only. Include the Terraform runner's egress and operator ranges. Empty allows any address."
  type        = list(string)
  default     = []
}

variable "sandbox_service_grant_terraform_cluster_admin" {
  description = "Grant sandbox_service_terraform_principal_id AKS Cluster Admin on the Sandbox Service cluster for installer Job management. Otherwise supply runner access through sandbox_service_operator_principal_ids or separately managed grants."
  type        = bool
  default     = false
  nullable    = false
}

variable "sandbox_service_terraform_principal_id" {
  description = "Pinned Entra object ID for the optional sandbox Terraform admin grant. Required with sandbox_service_grant_terraform_cluster_admin. Keep identical across CI and developer applies."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_loop_runtime || !var.sandbox_service_grant_terraform_cluster_admin || try(trimspace(var.sandbox_service_terraform_principal_id) != "", false)
    error_message = "Set sandbox_service_terraform_principal_id explicitly when sandbox_service_grant_terraform_cluster_admin is true."
  }
}

variable "sandbox_vault_private_dns_zone_id" {
  description = "With an existing application vault, supply the privatelink.vaultcore.azure.net zone linked to the deployment VNet for the sandbox PKI endpoint."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_loop_runtime || var.key_vault_id == null || can(regex("(?i)/privateDnsZones/privatelink[.]vaultcore[.]azure[.]net$", var.sandbox_vault_private_dns_zone_id))
    error_message = "With key_vault_id and Sandbox Service enabled, set sandbox_vault_private_dns_zone_id to the linked Key Vault private DNS zone ID."
  }
}

variable "sandbox_service_drain" {
  description = "Drain workers and uninstall the Sandbox Service while retaining its infrastructure and checkpoint storage. Keep enable_loop_runtime enabled during this step."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.sandbox_service_drain || var.enable_loop_runtime
    error_message = "Drain while enable_loop_runtime is true. Clear both flags only after the drain and installer cleanup."
  }
}

variable "key_vault_network_access" {
  description = "Networking for the module-created application vault. Public access stays enabled by default. Set network_acls to restrict public callers by IPv4 address, or disable public access when the Terraform runner has private connectivity. Removing network_acls later does not clear applied rules; set default_action to Allow instead. Private endpoints remain enabled. AzureServices bypass permits supported CMK services and is independent of caller RBAC."
  type = object({
    public_network_access_enabled = optional(bool, true)
    network_acls = optional(object({
      default_action = optional(string, "Deny")
      bypass         = optional(string, "AzureServices")
      ip_rules       = optional(set(string), [])
    }))
  })
  validation {
    condition     = var.key_vault_id == null || (var.key_vault_network_access.public_network_access_enabled && var.key_vault_network_access.network_acls == null)
    error_message = "Configure networking on caller-provided Key Vaults separately. key_vault_network_access applies only to the module-created vault."
  }

  default  = {}
  nullable = false

  validation {
    condition = var.key_vault_network_access.network_acls == null ? true : (
      contains(["Allow", "Deny"], var.key_vault_network_access.network_acls.default_action) &&
      contains(["AzureServices", "None"], var.key_vault_network_access.network_acls.bypass)
    )
    error_message = "network_acls.default_action must be Allow or Deny, and bypass must be AzureServices or None."
  }

  validation {
    condition = var.key_vault_network_access.network_acls == null ? true : (
      length(var.key_vault_network_access.network_acls.ip_rules) == 0 ||
      (var.key_vault_network_access.public_network_access_enabled && var.key_vault_network_access.network_acls.default_action == "Deny")
    )
    error_message = "IP allowlists require public_network_access_enabled=true and network_acls.default_action=Deny."
  }
  validation {
    condition = var.key_vault_network_access.network_acls == null ? true : (
      (var.key_vault_network_access.public_network_access_enabled && var.key_vault_network_access.network_acls.default_action == "Allow") ||
      var.key_vault_network_access.network_acls.bypass == "AzureServices"
    )
    error_message = "Restricted application vaults require AzureServices bypass for the module's PostgreSQL and storage customer-managed encryption keys."
  }

}

variable "workload_identity" {
  description = "Effective application namespace and Kubernetes service account names for Azure federation. Match the Helm namespace and account names. Changing these subjects requires a coordinated rollout."
  type = object({
    namespace = optional(string, "braintrust")
    service_accounts = optional(object({
      api          = optional(string, "braintrust-api")
      brainstore   = optional(string, "brainstore")
      loop_runtime = optional(string, "braintrust-loop-runtime")
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition = (
      length(var.workload_identity.namespace) <= 63 &&
      can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", var.workload_identity.namespace))
    )
    error_message = "workload_identity.namespace must be a Kubernetes DNS label, at most 63 lowercase alphanumeric or hyphen characters."
  }

  validation {
    condition = alltrue([for name in values(var.workload_identity.service_accounts) :
      length(name) <= 253 && alltrue([for label in split(".", name) :
        length(label) <= 63 && can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", label))
      ])
    ])
    error_message = "Workload service account names must be valid Kubernetes DNS subdomains."
  }

  validation {
    condition     = length(distinct(values(var.workload_identity.service_accounts))) == length(values(var.workload_identity.service_accounts))
    error_message = "Use distinct service account names for each workload."
  }
}

variable "aks_gateway_api" {
  description = "Opt-in managed Gateway API on module-created AKS. Null leaves it unmanaged. Set enabled=false and apply to disable the controller before removing the configuration from a retained cluster. An optional public frontend reserves an IP and permits HTTPS from explicit IPv4 CIDRs."
  type = object({
    enabled = optional(bool, true)
    public_frontend = optional(object({
      allowed_source_cidrs           = set(string)
      nsg_rule_priority              = optional(number, 200)
      existing_vnet_access_confirmed = optional(bool, false)
    }))
  })
  default = null

  validation {
    condition     = var.aks_gateway_api == null || var.create_aks_cluster
    error_message = "aks_gateway_api requires create_aks_cluster=true."
  }

  validation {
    condition     = var.aks_gateway_api == null || !var.enable_front_door
    error_message = "Choose either aks_gateway_api or enable_front_door for application ingress."
  }

  validation {
    condition = try(var.aks_gateway_api.public_frontend, null) == null ? true : (
      var.aks_gateway_api.public_frontend.allowed_source_cidrs == null ? false : (
        length(var.aks_gateway_api.public_frontend.allowed_source_cidrs) > 0 &&
        alltrue([for cidr in var.aks_gateway_api.public_frontend.allowed_source_cidrs : can(cidrnetmask(cidr))])
      )
    )
    error_message = "public_frontend.allowed_source_cidrs must contain at least one IPv4 CIDR. Use 0.0.0.0/0 explicitly for unrestricted IPv4 clients."
  }

  validation {
    condition = try(var.aks_gateway_api.public_frontend, null) == null ? true : (
      var.aks_gateway_api.public_frontend.nsg_rule_priority >= 100 &&
      var.aks_gateway_api.public_frontend.nsg_rule_priority <= 4096 &&
      floor(var.aks_gateway_api.public_frontend.nsg_rule_priority) == var.aks_gateway_api.public_frontend.nsg_rule_priority
    )
    error_message = "public_frontend.nsg_rule_priority must be an integer from 100 through 4096, unused by other inbound rules on the services NSG."
  }

  validation {
    condition = try(var.aks_gateway_api.public_frontend, null) == null ? true : (
      var.existing_vnet.id == "" || var.aks_gateway_api.public_frontend.existing_vnet_access_confirmed
    )
    error_message = "For an existing VNet, its owner must configure the services subnet/NIC access and set public_frontend.existing_vnet_access_confirmed=true. This module does not modify existing network security groups."
  }
}
