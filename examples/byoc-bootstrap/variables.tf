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
