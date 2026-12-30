variable "tenant_id" {
  description = "Customer Entra tenant ID. Set it explicitly for new installations. Omit to retain the existing provider tenant selection."
  type        = string
  default     = null

  validation {
    condition = var.tenant_id == null ? true : (
      can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", var.tenant_id)) &&
      var.tenant_id != "00000000-0000-0000-0000-000000000000"
    )
    error_message = "Supply a nonzero Entra tenant GUID."
  }
}

variable "subscription_id" {
  description = "Customer subscription ID. Authenticate as its bootstrap administrator."
  type        = string
}

variable "binding_name" {
  description = "Stable regional bootstrap name, for example customer-eastus2."
  type        = string
}

variable "location" {
  description = "Azure region for this bootstrap."
  type        = string
  default     = "eastus2"
}

variable "aws_token_issuer" {
  description = "Exact AWS account outbound-federation issuer URL."
  type        = string
}

variable "aws_deployment_role_arn" {
  description = "Dedicated AWS source role ARN, including any IAM path."
  type        = string
}

variable "state_storage_account_name" {
  description = "Globally unique deployment-state account name."
  type        = string
}

variable "workload_resource_groups" {
  description = "Approved workload groups, keyed by stable data-plane ID."
  type        = map(object({ name = optional(string), create = optional(bool, true) }))
  default     = { default = {} }
}

variable "protected_principal_ids" {
  description = "Customer directory service principal object IDs to exclude from direct Deployment role assignment changes, independent of human access."
  type        = set(string)
  default     = []
}

variable "enable_human_permissions" {
  description = "Install human role definitions and assign standing Observer access to configured groups. PIM manages Diagnostics activation."
  type        = bool
  default     = false
  nullable    = false
}

variable "observer_groups" {
  description = "Standalone Observer groups keyed by stable labels. Leave empty when using regional_support."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "observer_aks_clusters" {
  description = "Approved AKS clusters for standing Observer Kubernetes access, keyed by stable target label."
  type = map(object({
    plane = string
    name  = string
  }))
  default  = {}
  nullable = false
}
