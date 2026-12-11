variable "subscription_id" {
  description = "Dedicated sandbox subscription ID. Authenticate as its bootstrap administrator."
  type        = string
}

variable "binding_name" {
  description = "Stable sandbox binding name, for example azure-iam-lab."
  type        = string
}

variable "location" {
  description = "Region for the experiment."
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

variable "create_boundary_fixtures" {
  description = "Create inert protected identities/roles for Observer, Diagnostics, and Support Activation negative tests. These are not implemented support profiles."
  type        = bool
  default     = false
}

variable "workload_resource_groups" {
  description = "Approved workload groups, keyed by stable data-plane ID."
  type        = map(object({ name = optional(string), create = optional(bool, true) }))
  default     = { default = {} }
}

variable "fixture_workload_key" {
  description = "Enrolled group selected by the small runtime fixture and inert support sentinels."
  type        = string
  default     = "default"
  validation {
    condition     = contains(keys(var.workload_resource_groups), var.fixture_workload_key)
    error_message = "Select a fixture_workload_key enrolled by this bootstrap."
  }
}

variable "enable_deployment_permissions" {
  description = "Opt in to native functional IAM/data grants while adversarial acceptance is deferred."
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
