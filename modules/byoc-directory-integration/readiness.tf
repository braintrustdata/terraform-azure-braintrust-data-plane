# The customer links extensions to the Diagnostics Member policy in Entra.
# Only read this group's rules. Never change tenant defaults or repair drift.
data "msgraph_resource" "member_rules" {
  count                  = local.integrating ? 1 : 0
  api_version            = "beta"
  url                    = "policies/roleManagementPolicies/${azuread_group_role_management_policy.diagnostics.id}/rules"
  response_export_values = { rules = "value" }
}

locals {
  member_rules  = { for rule in try(data.msgraph_resource.member_rules[0].output.rules, []) : rule.id => rule }
  approval      = try(local.member_rules["Approval_EndUser_Assignment"].setting, null)
  enabled_rules = try(toset(local.member_rules["Enablement_EndUser_Assignment"].enabledRules), toset([]))

  # Require the exact stage-to-extension mapping, including the second check
  # after manual approval. A disabled placeholder does not count as a link.
  expected_links = { for stage, extension in data.msgraph_resource.verified_extension :
    "CustomExtension_${title(stage)}_EndUser_Assignment" => extension.output.id
  }
  active_links = { for id, rule in local.member_rules :
    id => try(rule.customExtensionId, null)
    if try(
      rule["@odata.type"] == "#microsoft.graph.unifiedRoleManagementPolicyCustomExtensionRule" &&
      rule.target.caller == "EndUser" && rule.target.level == "Assignment" && rule.isEnabled,
      false
    )
  }

  # Customer approval must use exactly one stage with the designated group.
  approval_stage = try(one(local.approval.approvalStages), null)
  # This PIM policy endpoint returns id/isBackup subject-set fields.
  # Entitlement-management groupMembers examples use a different contract.
  primary_approver = try(one(local.approval_stage.primaryApprovers), null)
  approver_group = try(
    local.primary_approver["@odata.type"] == "#microsoft.graph.groupMembers" &&
    local.primary_approver.isBackup == false ? local.primary_approver.id : null,
    null
  )
  # Require the supported single-stage configuration. Unknown escalation
  # fields need an operator readback before this gate can accept them.
  approval_stage_supported = try(
    local.approval_stage.isEscalationEnabled == false &&
    length(local.approval_stage.escalationApprovers) == 0,
    false
  )
  approval_matches = try(
    local.approval.isApprovalRequired == local.customer_approval &&
    (!local.customer_approval || (
      length(local.approval.approvalStages) == 1 &&
      local.approval_stage_supported &&
      local.approver_group == var.activation.approver_group_id
    )),
    false
  )

  eligibility_matches = try(
    local.member_rules["Expiration_Admin_Eligibility"].isExpirationRequired == false,
    false
  )

  required_rules   = ["MultiFactorAuthentication", "Justification", "Ticketing"]
  maximum_duration = try(local.member_rules["Expiration_EndUser_Assignment"].maximumDuration, null)
  live_gate_matches = try(
    local.active_links == local.expected_links &&
    local.approval_matches && local.eligibility_matches &&
    local.maximum_duration == "PT2H" &&
    alltrue([for rule in local.required_rules : contains(local.enabled_rules, rule)]),
    false
  )
}
