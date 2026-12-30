variable "brainstore_license_key" {
  description = "The license key for Brainstore. Find this in Braintrust UI under Settings > Data Plane > Brainstore License Key."
  type        = string
  sensitive   = true
  default     = null
}

variable "key_vault_id" {
  description = "Optional existing application vault ARM ID. Customer-owned licensing requires this vault, populated before apply."
  type        = string
  default     = null
}

variable "existing_brainstore_license_key_secret_name" {
  description = "Customer-populated license secret in key_vault_id. Leave the inline brainstore_license_key unset when using this."
  type        = string
  default     = null
}

variable "brainstore_license_key_revision" {
  description = "Non-secret license version or rotation marker for rerunning the Loop installer."
  type        = string
  default     = ""
}

variable "sandbox_vault_private_dns_zone_id" {
  description = "ARM ID of an existing privatelink.vaultcore.azure.net zone. With an existing application vault and Loop, the example links this zone to the new VNet."
  type        = string
  default     = null
}

variable "sandbox_service_version_tag" {
  description = "Braintrust release for Loop Runtime and sandbox workers. Required with Loop enabled (the default); set to the same release as the Helm application images."
  type        = string
  default     = null
}
