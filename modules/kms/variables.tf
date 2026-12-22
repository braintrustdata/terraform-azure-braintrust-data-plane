variable "deployment_name" {
  type        = string
  description = "Name of the Braintrust deployment"
}

variable "resource_group_name" {
  type        = string
  description = "Name of the resource group"
}

variable "location" {
  type        = string
  description = "Azure region to deploy resources to"
}

variable "private_endpoint_subnet_id" {
  type        = string
  description = "ID of the subnet to create the private endpoint in"
}

variable "virtual_network_id" {
  type        = string
  description = "ID of the virtual network to link with the private DNS zone"
}


variable "custom_tags" {
  type        = map(string)
  description = "Additional tags to apply to all resources"
  default     = {}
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
    condition     = !var.grant_terraform_key_vault_administrator || try(trimspace(var.terraform_key_vault_administrator_principal_id) != "", false)
    error_message = "Set terraform_key_vault_administrator_principal_id explicitly when grant_terraform_key_vault_administrator is true."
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
