# The VNet and its subnets ignore address changes after creation, so the vnet
# module must report what is deployed. The Sandbox Service derives its egress
# gateway address and NSG rules from these outputs.
mock_provider "azurerm" {
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo-main/subnets/mock" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/networkSecurityGroups/mock" }
  }
}

run "fresh_deployment_is_known_at_plan" {
  command = plan
  module {
    source = "./modules/vnet"
  }
  variables {
    deployment_name         = "demo"
    resource_group_name     = "demo"
    location                = "eastus2"
    vnet_name               = "main"
    vnet_address_space_cidr = "10.175.0.0/20"
  }
  assert {
    condition = (
      output.vnet_address_space == "10.175.0.0/20" &&
      output.services_subnet_cidr == "10.175.0.0/21" &&
      output.private_endpoint_subnet_cidr == "10.175.8.0/26"
    )
    error_message = "A new deployment must know its default layout at plan time."
  }
}

run "earlier_layout" {
  command = apply
  module {
    source = "./modules/vnet"
  }
  variables {
    deployment_name              = "demo"
    resource_group_name          = "demo"
    location                     = "eastus2"
    vnet_name                    = "main"
    vnet_address_space_cidr      = "10.175.0.0/20"
    services_subnet_cidr         = "10.175.0.0/22"
    private_endpoint_subnet_cidr = "10.175.4.32/27"
  }
  assert {
    condition     = output.services_subnet_cidr == "10.175.0.0/22" && output.private_endpoint_subnet_cidr == "10.175.4.32/27"
    error_message = "The earlier subnet layout must apply as configured."
  }
}

# Same state as earlier_layout, now with the current defaults and a new address space.
run "reports_deployed_cidrs_after_defaults_change" {
  command = apply
  module {
    source = "./modules/vnet"
  }
  variables {
    deployment_name         = "demo"
    resource_group_name     = "demo"
    location                = "eastus2"
    vnet_name               = "main"
    vnet_address_space_cidr = "10.176.0.0/20"
  }
  assert {
    condition = (
      output.vnet_address_space == "10.175.0.0/20" &&
      output.services_subnet_cidr == "10.175.0.0/22" &&
      output.private_endpoint_subnet_cidr == "10.175.4.32/27"
    )
    error_message = "Outputs must report the deployed CIDRs, got ${output.vnet_address_space}, ${output.services_subnet_cidr} and ${output.private_endpoint_subnet_cidr}."
  }
}
