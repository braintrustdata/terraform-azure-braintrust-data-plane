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

variable "tags" {
  description = "Additional resource tags. Ownership tags are fixed by this module; tags are not an authorization boundary."
  type        = map(string)
  default     = {}
}

variable "workload_resource_groups" {
  description = "Approved data-plane groups, keyed by stable data-plane ID. Bootstrap creates groups by default; set create=false and supply name to enroll an existing group. Removing a managed group requires explicit retirement."
  type = map(object({
    name   = optional(string)
    create = optional(bool, true)
  }))
  default = { default = {} }

  validation {
    condition = length(var.workload_resource_groups) > 0 && alltrue([
      for key, group in var.workload_resource_groups :
      can(regex("^[a-z][a-z0-9-]{0,19}$", key)) &&
      (group.create || group.name != null) &&
      (group.name == null ? true : can(regex("^[A-Za-z0-9_().-]{1,90}$", group.name)) && !endswith(group.name, "."))
    ])
    error_message = "Supply stable lowercase data-plane IDs (1-20 characters) and valid Azure group names; an existing group requires its name."
  }

  validation {
    condition = alltrue([
      for group in values(var.workload_resource_groups) :
      group.name == null ? true : lower(group.name) != lower("bt-${var.binding_name}-bootstrap")
    ])
    error_message = "The bootstrap group cannot be enrolled as a workload group."
  }

  validation {
    condition = length(distinct([
      for key, group in var.workload_resource_groups : lower(coalesce(group.name,
      key == "default" ? "bt-${var.binding_name}-workload" : "bt-${var.binding_name}-${key}-workload"))
    ])) == length(var.workload_resource_groups)
    error_message = "Each data plane must have a distinct workload group."
  }
}

variable "protected_principal_ids" {
  description = "Customer directory object IDs excluded from direct Deployment role assignment writes and deletes. Indirect access remains possible."
  type        = set(string)
  default     = []
  validation {
    condition = var.protected_principal_ids == null ? false : alltrue([
      for id in var.protected_principal_ids :
      can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", id)) &&
      id != "00000000-0000-0000-0000-000000000000"
    ])
    error_message = "Protected principals must be nonzero object GUIDs."
  }
}

variable "enable_human_permissions" {
  description = "Install human role definitions and grant standing Observer access to each supplied group. Diagnostics activation is separate."
  type        = bool
  default     = false
  nullable    = false
}

variable "observer_groups" {
  description = "Existing customer-tenant Entra group object IDs keyed by stable labels. Each receives management Observer access in every enrolled workload group. AKS access requires explicit observer_aks_clusters targets."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = var.enable_human_permissions || length(var.observer_groups) == 0
    error_message = "Observer groups require enable_human_permissions=true; they cannot be silently ignored."
  }

  validation {
    condition = alltrue([
      for label, id in var.observer_groups :
      can(regex("^[a-z][a-z0-9-]{0,39}$", label)) &&
      can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", id))
    ])
    error_message = "Observer groups need stable lowercase labels (1-40 letters, digits or hyphens, starting with a letter) and Entra group object GUIDs."
  }

  validation {
    condition     = length(distinct([for id in values(var.observer_groups) : try(lower(id), "")])) == length(var.observer_groups)
    error_message = "Each Observer group object ID must appear once, ignoring GUID letter case."
  }
}

variable "observer_aks_clusters" {
  description = "Verified AKS clusters that may receive standing Observer Kubernetes access. Add each target after checking Entra authentication, Azure RBAC and disabled local accounts."
  type = map(object({
    plane = string
    name  = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.observer_aks_clusters) == 0 || (var.enable_human_permissions && length(var.observer_groups) > 0)
    error_message = "Observer AKS targets require enabled human permissions and at least one Observer group."
  }

  validation {
    condition = alltrue([
      for label, target in var.observer_aks_clusters : try(
        can(regex("^[a-z][a-z0-9-]{0,48}$", label)) &&
        contains(keys(var.workload_resource_groups), target.plane) &&
        can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$", target.name)),
        false
      )
    ])
    error_message = "Observer AKS targets need stable labels, an enrolled plane and one cluster name."
  }

  validation {
    condition     = length(distinct([for target in values(var.observer_aks_clusters) : lower(jsonencode(target))])) == length(var.observer_aks_clusters)
    error_message = "Each Observer AKS cluster may appear only once."
  }
}
