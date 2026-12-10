locals {
  subscription_scope = "/subscriptions/${var.subscription_id}"
  fixture_role_guid  = uuidv5("url", "${local.subscription_scope}/braintrust-byoc/${var.binding_name}/fixture-dns-reader")
}

module "byoc_bootstrap" {
  source = "../../modules/byoc-bootstrap"

  binding_name                       = var.binding_name
  location                           = var.location
  aws_token_issuer                   = var.aws_token_issuer
  aws_deployment_role_arn            = var.aws_deployment_role_arn
  state_storage_account_name         = var.state_storage_account_name
  enable_dynamic_runtime_iam         = var.enable_dynamic_runtime_iam
  aws_assignment_controller_role_arn = var.aws_assignment_controller_role_arn
  protected_principal_ids            = [for identity in azurerm_user_assigned_identity.protected_fixture : identity.principal_id]
}
