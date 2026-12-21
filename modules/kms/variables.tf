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
