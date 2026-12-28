locals {
  gateway_public_frontend = try(var.aks_gateway_api.public_frontend, null)
}

# The infrastructure stage owns the address. The application Gateway owns its
# load-balancer attachment, which must be removed before this IP is destroyed.
resource "azurerm_public_ip" "gateway" {
  count = local.gateway_public_frontend != null ? 1 : 0

  name                = "${var.deployment_name}-gateway"
  location            = var.location
  resource_group_name = local.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  ip_version          = "IPv4"
  tags                = local.tags
}

# The managed services NSG has no inline rules. Keep this rule independent of
# AKS-managed NIC rules and the separate Loop sandbox/forward-proxy rules.
resource "azurerm_network_security_rule" "gateway_https" {
  count = local.gateway_public_frontend != null && var.existing_vnet.id == "" ? 1 : 0

  name                        = "AllowGatewayHttps"
  description                 = "HTTPS to the reserved application Gateway frontend"
  resource_group_name         = local.resource_group_name
  network_security_group_name = module.main_vnet[0].services_network_security_group_name
  priority                    = local.gateway_public_frontend.nsg_rule_priority
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "443"
  source_address_prefixes     = sort(local.gateway_public_frontend.allowed_source_cidrs)
  destination_address_prefix  = azurerm_public_ip.gateway[0].ip_address
}
