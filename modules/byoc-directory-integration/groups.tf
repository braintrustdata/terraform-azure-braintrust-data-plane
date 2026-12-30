resource "azuread_group" "support" {
  for_each                = toset(["observer", "diagnostics"])
  display_name            = "Braintrust BYOC - ${title(each.key)}"
  description             = each.key == "observer" ? "Package-managed Observer members." : "Only active PIM responders may hold membership."
  security_enabled        = true
  prevent_duplicate_names = true
  owners                  = var.owner_object_ids
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [members]
    postcondition {
      condition     = self.object_id != var.activation.approver_group_id
      error_message = "Support groups cannot approve their own access."
    }
  }
}

resource "azuread_group_role_management_policy" "diagnostics" {
  group_id = azuread_group.support["diagnostics"].object_id
  role_id  = "member"

  # The expiring Diagnostics package governs this eligibility. PIM activation
  # remains separate and always requires the checks below.
  eligible_assignment_rules {
    expiration_required = false
  }
  # This limit applies to customer administrators. Engineer activation is capped separately.
  active_assignment_rules {
    expiration_required                = true
    expire_after                       = "P15D"
    require_justification              = true
    require_multifactor_authentication = true
    require_ticket_info                = true
  }
  activation_rules {
    maximum_duration                   = "PT2H"
    require_justification              = true
    require_ticket_info                = true
    require_multifactor_authentication = true
    require_approval                   = local.customer_approval
    dynamic "approval_stage" {
      for_each = var.activation.approver_group_id[*]
      content {
        primary_approver {
          object_id = approval_stage.value
          type      = "groupMembers"
        }
      }
    }
  }
  notification_rules {
    eligible_activations {
      admin_notifications {
        notification_level    = "All"
        default_recipients    = true
        additional_recipients = sort(tolist(var.activation.notify))
      }
    }
  }
  lifecycle {
    prevent_destroy = true
  }
}
