module "directory" {
  source = "../../modules/byoc-directory-integration"

  existing_connected_organization_id = var.existing_connected_organization_id
  existing_enrollment_role_scope_id  = var.existing_enrollment_role_scope_id
  customer_tenant_id                 = var.customer_tenant_id
  owner_object_ids                   = var.owner_object_ids
  phase                              = var.phase
  braintrust                         = var.braintrust
  activation                         = var.activation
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
