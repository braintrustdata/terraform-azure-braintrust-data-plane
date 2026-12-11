output "deployment_identity" {
  description = "Deployment identity and exact configured trust; no credentials."
  value = {
    resource_id  = azurerm_user_assigned_identity.deployment.id
    client_id    = azurerm_user_assigned_identity.deployment.client_id
    principal_id = azurerm_user_assigned_identity.deployment.principal_id
    tenant_id    = data.azurerm_client_config.current.tenant_id
    issuer       = var.aws_token_issuer
    subject      = var.aws_deployment_role_arn
    audience     = "api://AzureADTokenExchange"
  }
}

output "workloads" {
  description = "Approved workload scopes, independent backends, and evidence destinations keyed by stable data-plane ID."
  value = { for key, group in local.workload_groups : key => {
    resource_group_id   = group.id
    resource_group_name = group.name
    location            = var.location
    state_backend = {
      resource_group_name  = azurerm_resource_group.bootstrap.name
      storage_account_name = azurerm_storage_account.state.name
      container_name       = azurerm_storage_container.state[key].name
      key                  = key == "default" ? "${var.binding_name}/terraform.tfstate" : "${var.binding_name}/${key}/terraform.tfstate"
      tenant_id            = data.azurerm_client_config.current.tenant_id
      subscription_id      = data.azurerm_client_config.current.subscription_id
      use_azuread_auth     = true
    }
    evidence = {
      storage_account_name = azurerm_storage_account.state.name
      container_name       = azurerm_storage_container.evidence[key].name
    }
  } }
}

output "scopes" {
  description = "Protected bootstrap scope and approved groups. Singular workload fields are legacy aliases for the default key."
  value = {
    subscription_id    = data.azurerm_client_config.current.subscription_id
    bootstrap_id       = azurerm_resource_group.bootstrap.id
    bootstrap_name     = azurerm_resource_group.bootstrap.name
    workload_id        = try(local.workload_groups["default"].id, null)
    workload_name      = try(local.workload_groups["default"].name, null)
    location           = var.location
    state_container_id = try(azurerm_storage_container.state["default"].id, null)
    workloads          = local.workload_groups
  }
}

output "state_backend" {
  description = "Legacy default-plane backend; use workloads for multiple planes. Null without the default key."
  value = try({
    resource_group_name  = azurerm_resource_group.bootstrap.name
    storage_account_name = azurerm_storage_account.state.name
    container_name       = azurerm_storage_container.state["default"].name
    key                  = "${var.binding_name}/terraform.tfstate"
    tenant_id            = data.azurerm_client_config.current.tenant_id
    subscription_id      = data.azurerm_client_config.current.subscription_id
    use_azuread_auth     = true
  }, null)
}

output "deployment_assignment_ids" {
  description = "Bootstrap-created grants for functional readback and the deferred security qualification."
  value = {
    infrastructure = { for key, grant in azurerm_role_assignment.infrastructure : key => grant.id }
    state          = { for key, grant in azurerm_role_assignment.state : key => grant.id }
    evidence       = { for key, grant in azurerm_role_assignment.evidence : key => grant.id }
    role_author    = { for key, grant in azurerm_role_assignment.role_author : key => grant.id }
    assignments    = { for key, grant in azurerm_role_assignment.runtime_assignments : key => grant.id }
  }
}

output "validation_status" {
  description = "Implementation status, not evidence of security acceptance."
  value       = "functional qualification passed; security acceptance open with confirmed workload IAM escalation"
}

output "human_access" {
  description = "Opt-in human role definitions and standing Observer assignments. Diagnostics has no assignments, federation, activation or expiry implementation here."
  value = {
    enabled = var.enable_human_permissions
    roles = { for key, role in azurerm_role_definition.human : key => {
      role_definition_id = role.role_definition_resource_id
      role_guid          = role.role_definition_id
      assignable_scopes  = role.assignable_scopes
    } }
    observer_assignments = { for key, grant in azurerm_role_assignment.human_observer : key => {
      id                 = grant.id
      scope              = grant.scope
      principal_id       = grant.principal_id
      role_definition_id = grant.role_definition_id
    } }
    diagnostics_activation_implemented = false
  }
}
