mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id       = "00000000-0000-0000-0000-000000000001"
      subscription_id = "00000000-0000-0000-0000-000000000002"
      object_id       = "00000000-0000-0000-0000-0000000000ee"
    }
  }
  mock_resource "azurerm_key_vault" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv"
    }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
    }
  }
  mock_resource "azurerm_private_endpoint" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateEndpoints/demo-kv"
    }
  }
  mock_resource "azurerm_application_security_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/applicationSecurityGroups/demo-kv"
    }
  }

}
mock_provider "time" {}

variables {
  deployment_name            = "demo"
  resource_group_name        = "demo"
  location                   = "eastus2"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo/subnets/endpoint"
  virtual_network_id         = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo"
}

run "admin_grant_off_by_default" {
  command = plan
  module { source = "./modules/kms" }
  assert {
    condition     = length(azurerm_role_assignment.terraform_key_vault_administrator) == 0 && length(time_sleep.terraform_key_vault_administrator) == 0
    error_message = "The module must not grant application vault administration by default."
  }
}

run "ci_admin_grant" {
  command = apply
  module { source = "./modules/kms" }
  variables {
    grant_terraform_key_vault_administrator        = true
    terraform_key_vault_administrator_principal_id = "00000000-0000-0000-0000-0000000000ee"
  }
  assert {
    condition = (
      azurerm_role_assignment.terraform_key_vault_administrator[0].principal_id == var.terraform_key_vault_administrator_principal_id &&
      azurerm_role_assignment.terraform_key_vault_administrator[0].scope == output.key_vault_id &&
      azurerm_role_assignment.terraform_key_vault_administrator[0].role_definition_name == "Key Vault Administrator"
    )
    error_message = "The optional grant must target the pinned principal on the application vault."
  }
}

run "another_runner_keeps_ci_admin" {
  command = plan
  module { source = "./modules/kms" }
  variables {
    grant_terraform_key_vault_administrator        = true
    terraform_key_vault_administrator_principal_id = "00000000-0000-0000-0000-0000000000ee"
  }
  override_data {
    target = data.azurerm_client_config.current
    values = {
      object_id       = "00000000-0000-0000-0000-000000000099"
      tenant_id       = "00000000-0000-0000-0000-000000000001"
      subscription_id = "00000000-0000-0000-0000-000000000002"
    }
  }
  assert {
    condition     = azurerm_role_assignment.terraform_key_vault_administrator[0].principal_id == var.terraform_key_vault_administrator_principal_id
    error_message = "Changing the signed-in runner must not transfer the application vault admin grant from CI to that runner."
  }
}

run "admin_grant_requires_pinned_principal" {
  command = plan
  module { source = "./modules/kms" }
  variables { grant_terraform_key_vault_administrator = true }
  expect_failures = [var.terraform_key_vault_administrator_principal_id]
}

run "admin_grant_rejects_blank_principal" {
  command = plan
  module { source = "./modules/kms" }
  variables {
    grant_terraform_key_vault_administrator        = true
    terraform_key_vault_administrator_principal_id = "  "
  }
  expect_failures = [var.terraform_key_vault_administrator_principal_id]
}

run "default_network_access" {
  command = plan
  module { source = "./modules/kms" }
  assert {
    condition     = azurerm_key_vault.main.public_network_access_enabled && length(azurerm_key_vault.main.network_acls) == 0
    error_message = "Default application vault networking must keep public access and omit firewall rules."
  }
}

run "restricted_public_network" {
  command = plan
  module { source = "./modules/kms" }
  variables {
    key_vault_network_access = { network_acls = { ip_rules = ["203.0.113.10/32"] } }
  }
  assert {
    condition = (
      azurerm_key_vault.main.public_network_access_enabled &&
      azurerm_key_vault.main.network_acls[0].default_action == "Deny" &&
      azurerm_key_vault.main.network_acls[0].bypass == "AzureServices" &&
      toset(azurerm_key_vault.main.network_acls[0].ip_rules) == toset(["203.0.113.10/32"]) &&
      toset(azurerm_private_endpoint.key_vault.private_service_connection[0].subresource_names) == toset(["vault"])
    )
    error_message = "Restrict public clients while retaining CMK bypass and the private endpoint."
  }
}

run "private_network" {
  command = plan
  module { source = "./modules/kms" }
  variables {
    key_vault_network_access = {
      public_network_access_enabled = false
      network_acls                  = { bypass = "AzureServices" }
    }
  }
  assert {
    condition = (
      !azurerm_key_vault.main.public_network_access_enabled &&
      azurerm_key_vault.main.network_acls[0].bypass == "AzureServices" &&
      azurerm_private_dns_zone.key_vault.name == "privatelink.vaultcore.azure.net"
    )
    error_message = "Private mode must disable public access and retain private DNS."
  }
}

run "private_network_defaults_to_cmk_bypass" {
  command = plan
  module { source = "./modules/kms" }
  variables {
    key_vault_network_access = { public_network_access_enabled = false }
  }
  assert {
    condition = (
      !azurerm_key_vault.main.public_network_access_enabled &&
      length(azurerm_key_vault.main.network_acls) == 1 &&
      azurerm_key_vault.main.network_acls[0].default_action == "Deny" &&
      azurerm_key_vault.main.network_acls[0].bypass == "AzureServices"
    )
    error_message = "Disabling public access without network_acls must still send the trusted-service exception for CMK."
  }
}

run "reject_ignored_allowlist" {
  command = plan
  module { source = "./modules/kms" }
  variables {
    key_vault_network_access = { network_acls = { default_action = "Allow", ip_rules = ["203.0.113.10/32"] } }
  }
  expect_failures = [var.key_vault_network_access]
}

run "reject_private_allowlist" {
  command = plan
  module { source = "./modules/kms" }
  variables {
    key_vault_network_access = { public_network_access_enabled = false, network_acls = { ip_rules = ["203.0.113.10/32"] } }
  }
  expect_failures = [var.key_vault_network_access]
}

run "reject_invalid_firewall_enum" {
  command = plan
  module { source = "./modules/kms" }
  variables { key_vault_network_access = { network_acls = { bypass = "All" } } }
  expect_failures = [var.key_vault_network_access]
}

run "reject_restricted_vault_without_cmk_bypass" {
  command = plan
  module { source = "./modules/kms" }
  variables { key_vault_network_access = { network_acls = { bypass = "None" } } }
  expect_failures = [var.key_vault_network_access]
}

run "reject_private_vault_without_cmk_bypass" {
  command = plan
  module { source = "./modules/kms" }
  variables { key_vault_network_access = { public_network_access_enabled = false, network_acls = { default_action = "Allow", bypass = "None" } } }
  expect_failures = [var.key_vault_network_access]
}
