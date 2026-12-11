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

variable "enable_deployment_permissions" {
  description = "Opt in to the native Deployment IAM/data permission package and its documented workload authority."
  type        = bool
  default     = false
}

variable "enable_human_permissions" {
  description = "Create review-stage human role definitions. Diagnostics activation/expiry remain separate."
  type        = bool
  default     = false
  nullable    = false
}

variable "observer_groups" {
  description = "Existing customer-tenant Observer Entra group object IDs keyed by stable labels; empty installs definitions only."
  type        = map(string)
  default     = {}
  nullable    = false
}
