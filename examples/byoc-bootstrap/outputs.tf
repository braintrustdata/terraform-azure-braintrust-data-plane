output "deployment_identity" {
  description = "Configured Deployment identity and federation claims."
  value       = module.byoc_bootstrap.deployment_identity
}

output "state_backend" {
  description = "Separate workload backend settings; do not use for bootstrap's own state."
  value       = module.byoc_bootstrap.state_backend
}

output "runtime_iam_fixture_inputs" {
  description = "Input object for the separately authenticated runtime-IAM fixture."
  value = {
    subscription_id      = var.subscription_id
    tenant_id            = module.byoc_bootstrap.deployment_identity.tenant_id
    binding_name         = var.binding_name
    location             = var.location
    workload_id          = module.byoc_bootstrap.workloads[var.fixture_workload_key].resource_group_id
    workload_name        = module.byoc_bootstrap.workloads[var.fixture_workload_key].resource_group_name
    runtime_role_guid    = local.fixture_role_guid
    deployment_client_id = module.byoc_bootstrap.deployment_identity.client_id
    deployment_principal = module.byoc_bootstrap.deployment_identity.principal_id
  }
}

output "boundary_test_targets" {
  description = "Resource identifiers for negative tests. Readback/plan output is not proof that Azure denies modification."
  value = {
    bootstrap_scope      = module.byoc_bootstrap.scopes.bootstrap_id
    deployment_grants    = module.byoc_bootstrap.deployment_assignment_ids
    protected_identities = { for name, identity in azurerm_user_assigned_identity.protected_fixture : name => identity.id }
    fixture_roles        = { for name, role in azurerm_role_definition.protected_fixture : name => role.role_definition_resource_id }
    fixture_grants       = { for name, grant in azurerm_role_assignment.protected_fixture : name => grant.id }
  }
}

output "workloads" {
  description = "Approved groups and independent state/evidence destinations."
  value       = module.byoc_bootstrap.workloads
}

output "human_access" {
  description = "Human definition IDs and optional standing Observer grants; no Diagnostics activation."
  value       = module.byoc_bootstrap.human_access
}
