mock_provider "azurerm" {
  override_during = plan
  mock_data "azurerm_client_config" {
    defaults = {
      subscription_id = "11111111-1111-4111-8111-111111111111"
      tenant_id       = "22222222-2222-4222-8222-222222222222"
      object_id       = "55555555-5555-4555-8555-555555555555"
      client_id       = "66666666-6666-4666-8666-666666666666"
    }
  }
}

variables {
  bootstrap = {
    subscription_id      = "11111111-1111-4111-8111-111111111111"
    tenant_id            = "22222222-2222-4222-8222-222222222222"
    binding_name         = "iam-lab"
    location             = "eastus2"
    workload_id          = "/subscriptions/11111111-1111-4111-8111-111111111111/resourceGroups/bt-iam-lab-workload"
    workload_name        = "bt-iam-lab-workload"
    runtime_role_guid    = "77777777-7777-4777-8777-777777777777"
    deployment_client_id = "66666666-6666-4666-8666-666666666666"
    deployment_principal = "55555555-5555-4555-8555-555555555555"
  }
}

run "runtime_role_is_workload_scoped_and_data_free" {
  command = plan

  assert {
    condition     = azurerm_role_assignment.dns_reader.scope == var.bootstrap.workload_id && azurerm_role_assignment.dns_reader.principal_type == "ServicePrincipal" && azurerm_role_definition.dns_reader.assignable_scopes == tolist([var.bootstrap.workload_id]) && azurerm_role_definition.dns_reader.permissions[0].actions == tolist(["Microsoft.Network/privateDnsZones/read"]) && length(azurerm_role_definition.dns_reader.permissions[0].data_actions) == 0
    error_message = "The fixture role and service-principal grant must remain workload-scoped, with DNS metadata permissions only."
  }
}

run "reject_admin_caller_as_permission_proof" {
  command = plan
  override_data {
    override_during = plan
    target          = data.azurerm_client_config.current
    values = {
      object_id = "33333333-3333-4333-8333-333333333333"
    }
  }
  expect_failures = [terraform_data.deployment_caller]
}
