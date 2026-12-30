variable "customer_tenant_id" {
  description = "Customer directory containing the support groups. Both providers must target this tenant."
  type        = string
  nullable    = false
  validation {
    condition     = can(regex(local.guid, var.customer_tenant_id)) && var.customer_tenant_id != local.zero
    error_message = "Supply the customer tenant ID as a nonzero lowercase GUID."
  }
}

variable "owner_object_ids" {
  description = "Customer custodians of the groups and local applications. Owners can change access."
  type        = set(string)
  nullable    = false
  validation {
    condition = length(var.owner_object_ids) > 0 && alltrue([for id in var.owner_object_ids :
      can(regex(local.guid, id)) && id != local.zero
    ])
    error_message = "Supply at least one customer owner using lowercase object GUIDs."
  }
}

variable "existing_connected_organization_id" {
  description = "Optional customer-owned proposed connected organization for this exact publisher tenant. Read and verify it without adopting or changing it."
  type        = string
  default     = null
  validation {
    condition = var.existing_connected_organization_id == null ? true : (
      can(regex(local.guid, var.existing_connected_organization_id)) &&
      var.existing_connected_organization_id != local.zero
    )
    error_message = "Supply an existing proposed connected organization ID as a nonzero lowercase GUID, or leave null for a new publisher connection."
  }
}

variable "existing_enrollment_role_scope_id" {
  description = "Recovery only. Exact existing Enroll resourceRoleScope ID after independently reconciling an uncertain create. The module verifies the full package grant before delegation."
  type        = string
  default     = null
  validation {
    condition = var.existing_enrollment_role_scope_id == null ? true : (
      can(regex("^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}_[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$", var.existing_enrollment_role_scope_id)) &&
      !contains(split("_", var.existing_enrollment_role_scope_id), local.zero)
    )
    error_message = "Use the exact reconciled role-and-scope ID returned by Graph, or null for a new association."
  }
}

variable "phase" {
  description = "Advance from register to integrate after linking PIM, then delegate after independent review."
  type        = string
  nullable    = false
  validation {
    condition     = contains(["register", "integrate", "delegate"], var.phase)
    error_message = "Choose register, integrate or delegate."
  }
}

variable "braintrust" {
  description = "Publisher tenant, separate assignment and enrollment applications, Enroll role and HTTPS callback hostname verified with Braintrust."
  type = object({
    tenant_id             = string
    assignments_client_id = string
    enrollment_client_id  = string
    enrollment_role_id    = string
    callback_host         = string
  })
  nullable = false
  validation {
    condition = try(
      alltrue([for id in [var.braintrust.tenant_id, var.braintrust.assignments_client_id, var.braintrust.enrollment_client_id, var.braintrust.enrollment_role_id] :
        can(regex(local.guid, id)) && id != local.zero
      ]) &&
      length(distinct([
        var.customer_tenant_id, var.braintrust.tenant_id,
        var.braintrust.assignments_client_id, var.braintrust.enrollment_client_id
      ])) == 4 &&
      length(var.braintrust.callback_host) <= 253 &&
      can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.])+[a-z]{2,63}$", var.braintrust.callback_host)),
    false)
    error_message = "Supply distinct tenant/application GUIDs, a nonzero Enroll role GUID and a verified lowercase DNS hostname without scheme, path, port or query."
  }
}

variable "activation" {
  description = "Braintrust incident authorization in both modes. Customer mode also requires a separate customer approver group."
  type = object({
    mode              = string
    approver_group_id = optional(string)
    notify            = set(string)
  })
  nullable = false
  validation {
    condition = var.activation.mode == "customer" ? (
      can(regex(local.guid, var.activation.approver_group_id)) && var.activation.approver_group_id != local.zero
    ) : var.activation.mode == "braintrust" && var.activation.approver_group_id == null
    error_message = "Use braintrust without an approver group, or customer with a valid group ID."
  }
  validation {
    condition = try(length(var.activation.notify) > 0 && alltrue([
      for email in var.activation.notify : can(regex("^[^ @]+@[^ @]+[.][^ @]+$", email))
    ]), false)
    error_message = "Supply customer notification mailboxes."
  }
}

locals {
  guid              = "^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$"
  zero              = "00000000-0000-0000-0000-000000000000"
  customer_approval = var.activation.mode == "customer"
  integrating       = contains(["integrate", "delegate"], var.phase)
  delegating        = var.phase == "delegate"
}

data "azuread_client_config" "customer" {
  lifecycle {
    postcondition {
      condition     = self.tenant_id == var.customer_tenant_id
      error_message = "The AzureAD provider must use the reviewed customer directory."
    }
  }
}
