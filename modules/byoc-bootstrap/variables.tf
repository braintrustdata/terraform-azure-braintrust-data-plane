variable "binding_name" {
  description = "Stable customer/environment binding name used for bootstrap resources and role IDs."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,29}$", var.binding_name))
    error_message = "Use 3-30 lowercase letters, digits, or hyphens, beginning with a letter."
  }
}

variable "location" {
  description = "Azure region for the managed identity and state account."
  type        = string
}

variable "aws_token_issuer" {
  description = "Exact account-specific issuer returned by AWS outbound federation; not an STS API endpoint."
  type        = string

  validation {
    condition     = can(regex("^https://[a-z0-9-]+\\.tokens\\.sts\\.global\\.api\\.aws$", var.aws_token_issuer))
    error_message = "Supply the exact commercial-AWS HTTPS outbound-federation issuer without a trailing slash."
  }
}

variable "aws_deployment_role_arn" {
  description = "Exact dedicated AWS IAM role ARN expected in the token's sub claim. Assumed-role session ARNs and wildcards are not accepted."
  type        = string

  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:role/[A-Za-z0-9_+=,.@/-]+$", var.aws_deployment_role_arn))
    error_message = "Supply one commercial AWS IAM role ARN, including its path if present."
  }
}

variable "state_storage_account_name" {
  description = "Globally unique name for the protected deployment-state account. Bootstrap itself must use a different backend."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.state_storage_account_name))
    error_message = "Storage account names require 3-24 lowercase letters or digits."
  }
}

variable "enable_experimental_runtime_iam" {
  description = "Sandbox-only opt-in to runtime custom-role authoring and conditional role-assignment management. This does not establish an accepted privilege boundary."
  type        = bool
  default     = false
}

variable "runtime_role_definition_ids" {
  description = "Reviewed role GUIDs that Deployment may assign/remove in the workload resource group. Mutable custom roles require the escalation experiment described in deployment.md."
  type        = set(string)
  default     = []

  validation {
    condition = alltrue([
      for id in var.runtime_role_definition_ids :
      can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", id))
    ])
    error_message = "Use role GUIDs rather than names, full resource IDs, or wildcards."
  }

  validation {
    condition     = !var.enable_experimental_runtime_iam || length(var.runtime_role_definition_ids) > 0
    error_message = "Experimental runtime IAM requires a nonempty reviewed role GUID allowlist."
  }
}

variable "protected_principal_ids" {
  description = "Additional protected service-principal GUIDs, such as Support Activation. Deployment's principal is always protected automatically. Users/groups are excluded by the assignment condition."
  type        = set(string)
  default     = []

  validation {
    condition = alltrue([
      for id in var.protected_principal_ids :
      can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", id))
    ])
    error_message = "Protected principals must be object GUIDs."
  }
}

variable "tags" {
  description = "Additional resource tags. Ownership tags are fixed by this module; tags are not an authorization boundary."
  type        = map(string)
  default     = {}
}
