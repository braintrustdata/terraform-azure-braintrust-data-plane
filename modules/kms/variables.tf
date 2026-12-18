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
  description = "Opt in to granting the Terraform caller Key Vault Administrator on the module-created application vault. Otherwise provision key and secret permissions separately."
  type        = bool
  default     = false
  nullable    = false
}
