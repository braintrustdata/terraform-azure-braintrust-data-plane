locals {
  subscription_scope = "/subscriptions/${var.subscription_id}"
  fixture_role_guid  = uuidv5("url", "${local.subscription_scope}/braintrust-byoc/${var.binding_name}/fixture-dns-reader")
}

module "byoc_bootstrap" {
  source = "../../modules/byoc-bootstrap"

  binding_name                  = var.binding_name
  location                      = var.location
  aws_token_issuer              = var.aws_token_issuer
  aws_deployment_role_arn       = var.aws_deployment_role_arn
  state_storage_account_name    = var.state_storage_account_name
  workload_resource_groups      = var.workload_resource_groups
  enable_deployment_permissions = var.enable_deployment_permissions
  enable_human_permissions      = var.enable_human_permissions
  observer_groups               = var.observer_groups
  protected_principal_ids       = [for identity in azurerm_user_assigned_identity.protected_fixture : identity.principal_id]
}
