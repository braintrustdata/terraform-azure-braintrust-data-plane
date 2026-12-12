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
  description = "ID of the subnet for Redis private endpoint"
}

variable "redis_sku_name" {
  type        = string
  description = "SKU name for the Azure Managed Redis instance, for example Balanced_B5. Managed Redis cannot scale down."
  default     = "Balanced_B5"
}

variable "virtual_network_id" {
  type        = string
  description = "ID of the virtual network"
}

variable "key_vault_id" {
  description = "The ID of the Key Vault where Redis secrets will be stored"
  type        = string
}

variable "existing_redis_private_dns_zone_id" {
  description = "Advanced: Use an existing private dns zone id for redis private endpoint. Only needed if you want to deploy two data planes into the same VNet. Leave blank to auto-create one."
  type        = string
  default     = ""
}

variable "custom_tags" {
  type        = map(string)
  description = "Additional tags to apply to all resources"
  default     = {}
}
