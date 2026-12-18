module "byoc_bootstrap" {
  source = "../../modules/byoc-bootstrap"

  binding_name               = var.binding_name
  location                   = var.location
  aws_token_issuer           = var.aws_token_issuer
  aws_deployment_role_arn    = var.aws_deployment_role_arn
  state_storage_account_name = var.state_storage_account_name
  workload_resource_groups   = var.workload_resource_groups
  enable_human_permissions   = var.enable_human_permissions
  observer_groups            = var.regional_support == null ? var.observer_groups : { support = var.regional_support.observer_group_id }
  protected_principal_ids = var.regional_support == null ? [] : [
    var.regional_support.assignments_principal_id,
    var.regional_support.activation_principal_id,
    var.regional_support.callback_principal_id,
  ]
}
