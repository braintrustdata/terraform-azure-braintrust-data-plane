variable "installer_client_id" {
  description = "Customer-controlled Terraform application client ID. Supply credentials through the providers' environment."
  type        = string
  nullable    = false
  validation {
    condition = (
      can(regex("^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$", var.installer_client_id)) &&
      !contains([
        "00000000-0000-0000-0000-000000000000",
        var.braintrust.assignments_client_id,
        var.braintrust.enrollment_client_id
      ], var.installer_client_id)
    )
    error_message = "Use a dedicated customer installer, separate from either Braintrust application."
  }
}

variable "customer_tenant_id" {
  type = string
}

variable "owner_object_ids" {
  type = set(string)
}

variable "phase" {
  type = string
}

variable "braintrust" {
  type = object({
    tenant_id             = string
    assignments_client_id = string
    enrollment_client_id  = string
    enrollment_role_id    = string
    callback_host         = string
  })
}

variable "activation" {
  type = object({
    mode              = string
    approver_group_id = optional(string)
    notify            = set(string)
  })
}

variable "existing_connected_organization_id" {
  type    = string
  default = null
}

variable "existing_enrollment_role_scope_id" {
  type    = string
  default = null
}
