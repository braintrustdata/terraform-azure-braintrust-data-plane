variable "brainstore_license_key" {
  description = "The license key for Brainstore. Find this in Braintrust UI under Settings > Data Plane > Brainstore License Key."
  type        = string
  sensitive   = true
}

variable "sandbox_service_version_tag" {
  description = "Braintrust release for Loop Runtime and sandbox workers. Required with Loop enabled (the default); set to the same release as the Helm application images."
  type        = string
  default     = null
}
