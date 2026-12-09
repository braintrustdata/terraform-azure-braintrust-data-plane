output "deployment_identity" {
  description = "Deployment identity and exact configured trust. No credentials or assertions are returned."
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

output "scopes" {
  description = "Bootstrap-owned scope and workload scope delegated to Deployment."
  value = {
    subscription_id    = data.azurerm_client_config.current.subscription_id
    bootstrap_id       = azurerm_resource_group.bootstrap.id
    bootstrap_name     = azurerm_resource_group.bootstrap.name
    workload_id        = azurerm_resource_group.workload.id
    workload_name      = azurerm_resource_group.workload.name
    location           = var.location
    state_container_id = azurerm_storage_container.state.id
  }
}

output "state_backend" {
  description = "AzureRM backend settings for a separate workload configuration. Configure authentication separately."
  value = {
    resource_group_name  = azurerm_resource_group.bootstrap.name
    storage_account_name = azurerm_storage_account.state.name
    container_name       = azurerm_storage_container.state.name
    key                  = "${var.binding_name}/terraform.tfstate"
    tenant_id            = data.azurerm_client_config.current.tenant_id
    subscription_id      = data.azurerm_client_config.current.subscription_id
    use_azuread_auth     = true
  }
}

output "protected_role_definition_ids" {
  description = "Bootstrap-owned custom delegation definitions. These are not runtime roles."
  value       = { for key, role in azurerm_role_definition.runtime_iam : key => role.role_definition_resource_id }
}

output "deployment_assignment_ids" {
  description = "Bootstrap-owned Deployment grants for readback and negative testing."
  value = {
    infrastructure             = azurerm_role_assignment.infrastructure.id
    state                      = azurerm_role_assignment.state.id
    runtime_role_author        = one(azurerm_role_assignment.runtime_role_author[*].id)
    runtime_assignment_manager = one(azurerm_role_assignment.runtime_assignment_manager[*].id)
  }
}

output "runtime_assignment_condition" {
  description = "Candidate assignment restriction for review; null while experimental delegation is disabled."
  value       = var.enable_experimental_runtime_iam ? local.runtime_assignment_condition : null
}

output "validation_status" {
  description = "Static implementation status, not live authorization evidence."
  value       = "experimental; Azure federation, effective permissions, escalation resistance, and lifecycle not proven"
}
