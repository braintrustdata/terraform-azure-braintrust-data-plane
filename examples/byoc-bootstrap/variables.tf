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

variable "enable_dynamic_runtime_iam" {
  description = "Sandbox-only split-authority runtime IAM experiment."
  type        = bool
  default     = false
}

variable "aws_assignment_controller_role_arn" {
  description = "Separate AWS source role trusted by the protected assignment controller."
  type        = string
  default     = null
}
