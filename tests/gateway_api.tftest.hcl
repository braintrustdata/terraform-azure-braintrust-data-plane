mock_provider "azurerm" {
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test" }
  }
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/services" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.Network/networkSecurityGroups/test" }
  }
  mock_resource "azurerm_kubernetes_cluster" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.ContainerService/managedClusters/test" }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/test"
      principal_id = "00000000-0000-0000-0000-000000000001"
      client_id    = "00000000-0000-0000-0000-000000000002"
    }
  }
  mock_resource "azurerm_public_ip" {
    defaults = {
      id         = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.Network/publicIPAddresses/test-gateway"
      ip_address = "203.0.113.10"
    }
  }
}
mock_provider "azapi" {}
mock_provider "random" {}
mock_provider "http" {}
mock_provider "time" {}
mock_provider "kubernetes" {}

override_module {
  target = module.kms[0]
  outputs = {
    key_vault_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.KeyVault/vaults/test"
  }
}
override_module { target = module.database }
override_module { target = module.redis }
override_module {
  target = module.storage
  outputs = {
    storage_account_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.Storage/storageAccounts/test"
  }
}

variables {
  braintrust_org_name    = "gateway-test"
  deployment_name        = "gateway-test"
  brainstore_license_key = "test-only"
  location               = "eastus2"
  enable_loop_runtime    = false
  create_aks_cluster     = true
}

run "no_gateway_by_default" {
  command = plan
  assert {
    condition = (
      output.aks_gateway_api == null &&
      length(azurerm_public_ip.gateway) == 0 && length(azurerm_network_security_rule.gateway_https) == 0 &&
      module.k8s[0].gateway_api == null
    )
    error_message = "Default deployments must not acquire a controller, IP or ingress rule."
  }
}

run "controller_without_public_frontend" {
  command = apply
  variables { aks_gateway_api = {} }
  assert {
    condition = (
      output.aks_gateway_api.enabled && output.aks_gateway_api.gateway_class_name == "approuting-istio" &&
      output.aks_gateway_api.public_frontend == null &&
      length(azurerm_public_ip.gateway) == 0 && length(azurerm_network_security_rule.gateway_https) == 0
    )
    error_message = "Enabling the controller alone must not expose a public frontend."
  }
}

run "public_frontend_and_scoped_rule" {
  command = apply
  variables {
    aks_gateway_api = {
      public_frontend = { allowed_source_cidrs = ["203.0.113.0/24", "198.51.100.0/24"] }
    }
  }
  assert {
    condition = (
      azurerm_public_ip.gateway[0].allocation_method == "Static" &&
      azurerm_public_ip.gateway[0].sku == "Standard" && azurerm_public_ip.gateway[0].ip_version == "IPv4" &&
      azurerm_network_security_rule.gateway_https[0].destination_port_range == "443" &&
      azurerm_network_security_rule.gateway_https[0].protocol == "Tcp" &&
      azurerm_network_security_rule.gateway_https[0].destination_address_prefix == output.aks_gateway_api.public_frontend.ip_address &&
      toset(azurerm_network_security_rule.gateway_https[0].source_address_prefixes) == toset(["203.0.113.0/24", "198.51.100.0/24"]) &&
      azurerm_network_security_rule.gateway_https[0].priority == 200 &&
      azurerm_network_security_rule.gateway_https[0].network_security_group_name == module.main_vnet[0].services_network_security_group_name &&
      output.aks_gateway_api.public_frontend.name == azurerm_public_ip.gateway[0].name &&
      output.aks_gateway_api.public_frontend.id == azurerm_public_ip.gateway[0].id &&
      output.aks_gateway_api.public_frontend.resource_group_name == azurerm_public_ip.gateway[0].resource_group_name
    )
    error_message = "The application contract must identify the owned Standard IPv4, with client CIDRs permitted only on TCP 443 at that address."
  }
}

run "disabled_controller_retains_frontend" {
  command = apply
  variables {
    aks_gateway_api = {
      enabled         = false
      public_frontend = { allowed_source_cidrs = ["203.0.113.0/24", "198.51.100.0/24"] }
    }
  }
  assert {
    condition = (
      !output.aks_gateway_api.enabled &&
      output.aks_gateway_api.public_frontend.id == run.public_frontend_and_scoped_rule.aks_gateway_api.public_frontend.id &&
      output.aks_gateway_api.public_frontend.ip_address == run.public_frontend_and_scoped_rule.aks_gateway_api.public_frontend.ip_address
    )
    error_message = "Explicit disablement must reach the child module while preserving the reserved frontend."
  }
}

run "update_access_without_replacing_frontend" {
  command = apply
  variables {
    aks_gateway_api = {
      public_frontend = {
        allowed_source_cidrs = ["0.0.0.0/0"]
        nsg_rule_priority    = 250
      }
    }
  }
  assert {
    condition = (
      output.aks_gateway_api.enabled &&
      output.aks_gateway_api.public_frontend.id == run.public_frontend_and_scoped_rule.aks_gateway_api.public_frontend.id &&
      output.aks_gateway_api.public_frontend.ip_address == run.public_frontend_and_scoped_rule.aks_gateway_api.public_frontend.ip_address &&
      azurerm_network_security_rule.gateway_https[0].priority == 250 &&
      toset(azurerm_network_security_rule.gateway_https[0].source_address_prefixes) == toset(["0.0.0.0/0"])
    )
    error_message = "A deliberate public-access choice, rule-priority change and controller re-enable must preserve the frontend address."
  }
}

run "public_clients_require_explicit_choice" {
  command = plan
  variables {
    aks_gateway_api = { public_frontend = { allowed_source_cidrs = [] } }
  }
  expect_failures = [var.aks_gateway_api]
}

run "reject_null_client_cidrs" {
  command = plan
  variables {
    aks_gateway_api = { public_frontend = { allowed_source_cidrs = null } }
  }
  expect_failures = [var.aks_gateway_api]
}

run "cidrs_must_be_ipv4" {
  command = plan
  variables {
    aks_gateway_api = { public_frontend = { allowed_source_cidrs = ["::/0"] } }
  }
  expect_failures = [var.aks_gateway_api]
}

run "reject_service_tag_as_cidr" {
  command = plan
  variables {
    aks_gateway_api = { public_frontend = { allowed_source_cidrs = ["Internet"] } }
  }
  expect_failures = [var.aks_gateway_api]
}

run "reject_invalid_priority" {
  command = plan
  variables {
    aks_gateway_api = { public_frontend = { allowed_source_cidrs = ["0.0.0.0/0"], nsg_rule_priority = 200.5 } }
  }
  expect_failures = [var.aks_gateway_api]
}

run "requires_module_cluster" {
  command = plan
  variables {
    create_aks_cluster = false
    aks_gateway_api    = {}
  }
  expect_failures = [var.aks_gateway_api]
}

run "cannot_combine_front_door" {
  command = plan
  variables {
    enable_front_door = true
    aks_gateway_api   = {}
  }
  override_module { target = module.front_door[0] }
  expect_failures = [var.aks_gateway_api]
}

run "existing_vnet_requires_network_owner" {
  command = plan
  variables {
    existing_vnet = {
      id                                         = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/network/providers/Microsoft.Network/virtualNetworks/existing"
      name                                       = "existing"
      services_subnet_id                         = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/network/providers/Microsoft.Network/virtualNetworks/existing/subnets/services"
      private_endpoint_subnet_id                 = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/network/providers/Microsoft.Network/virtualNetworks/existing/subnets/endpoints"
      private_endpoint_network_security_group_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/network/providers/Microsoft.Network/networkSecurityGroups/endpoints"
      address_space                              = "10.175.0.0/20"
    }
    aks_gateway_api = { public_frontend = { allowed_source_cidrs = ["0.0.0.0/0"] } }
  }
  expect_failures = [var.aks_gateway_api]
}

run "existing_vnet_is_never_modified" {
  command = apply
  variables {
    existing_vnet = {
      id                                         = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/network/providers/Microsoft.Network/virtualNetworks/existing"
      name                                       = "existing"
      services_subnet_id                         = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/network/providers/Microsoft.Network/virtualNetworks/existing/subnets/services"
      private_endpoint_subnet_id                 = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/network/providers/Microsoft.Network/virtualNetworks/existing/subnets/endpoints"
      private_endpoint_network_security_group_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/network/providers/Microsoft.Network/networkSecurityGroups/endpoints"
      address_space                              = "10.175.0.0/20"
    }
    aks_gateway_api = {
      public_frontend = { allowed_source_cidrs = ["0.0.0.0/0"], existing_vnet_access_confirmed = true }
    }
  }
  assert {
    condition = (
      length(module.main_vnet) == 0 && length(azurerm_network_security_rule.gateway_https) == 0 &&
      output.services_network_security_group_id == "" && output.aks_gateway_api.public_frontend != null
    )
    error_message = "Existing network confirmation must never cause NSG or VNet modifications."
  }
}


run "front_door_remains_available" {
  command = plan
  variables {
    aks_gateway_api   = null
    enable_front_door = true
  }
  override_module { target = module.front_door[0] }
  assert {
    condition     = output.aks_gateway_api == null && length(module.front_door) == 1
    error_message = "The legacy Front Door path must remain available when the gateway profile is unset."
  }
}
