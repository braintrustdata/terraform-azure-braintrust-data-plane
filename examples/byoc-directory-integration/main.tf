module "directory" {
  source = "../../modules/byoc-directory-integration"

  customer_tenant_id = var.customer_tenant_id
  owner_object_ids   = var.owner_object_ids
  phase              = var.phase
  braintrust         = var.braintrust
  activation         = var.activation
}

output "registration" {
  value = module.directory.registration
}

output "support_configuration" {
  value = module.directory.support_configuration
}

output "regional_support" {
  value = module.directory.regional_support
}
