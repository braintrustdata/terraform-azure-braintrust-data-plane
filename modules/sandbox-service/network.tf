# Dedicated subnets in the main VNet, like the AWS module's three dedicated
# private subnets. Azure subnets span zones, so one node subnet is enough.
resource "azurerm_subnet" "nodes" {
  name                 = "${local.name_prefix}-sandbox-nodes"
  resource_group_name  = local.vnet_resource_group_name
  virtual_network_name = var.vnet_name
  address_prefixes     = [var.nodes_subnet_cidr]
  # The private Kubernetes API endpoint lives here; enable NSG enforcement on it.
  private_endpoint_network_policies = "Enabled"
}

resource "azurerm_subnet" "installer" {
  name                 = "${local.name_prefix}-sandbox-installer"
  resource_group_name  = local.vnet_resource_group_name
  virtual_network_name = var.vnet_name
  address_prefixes     = [var.installer_subnet_cidr]

  delegation {
    name = "container-apps"
    service_delegation {
      name    = "Microsoft.App/environments"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

# Application security groups play the role of the AWS system/worker
# security groups.
resource "azurerm_application_security_group" "system" {
  name                = "${local.name_prefix}-sandbox-system"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

resource "azurerm_application_security_group" "workers" {
  name                = "${local.name_prefix}-sandbox-workers"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

locals {
  cluster_cidrs = [var.nodes_subnet_cidr, var.pod_cidr]
}

# NSGs cannot filter Azure DNS (168.63.129.16) or IMDS, as AWS security groups
# cannot filter the VPC resolver; guest network policy is still enforced by the
# worker. The "Internet" service tag covers public addresses only, which
# replaces the AWS public IPv4 prefix lists.
resource "azurerm_network_security_group" "sandbox" {
  name                = "${local.name_prefix}-sandbox-nsg"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags

  # --- Inbound ---
  security_rule {
    name                                       = "AllowControllerToWorkers"
    priority                                   = 100
    direction                                  = "Inbound"
    access                                     = "Allow"
    protocol                                   = "Tcp"
    source_port_range                          = "*"
    destination_port_range                     = "9400"
    source_application_security_group_ids      = [azurerm_application_security_group.system.id]
    destination_application_security_group_ids = [azurerm_application_security_group.workers.id]
  }

  # Overlay pod traffic may keep its pod source address inside the cluster.
  security_rule {
    name                                       = "AllowClusterPodsToWorkers"
    priority                                   = 105
    direction                                  = "Inbound"
    access                                     = "Allow"
    protocol                                   = "Tcp"
    source_port_range                          = "*"
    destination_port_range                     = "9400"
    source_address_prefix                      = var.pod_cidr
    destination_application_security_group_ids = [azurerm_application_security_group.workers.id]
  }

  security_rule {
    name                                       = "AllowLoopRuntimeToWorkers"
    priority                                   = 110
    direction                                  = "Inbound"
    access                                     = "Allow"
    protocol                                   = "Tcp"
    source_port_range                          = "*"
    destination_port_range                     = "9400"
    source_address_prefixes                    = var.data_plane_subnet_cidrs
    destination_application_security_group_ids = [azurerm_application_security_group.workers.id]
  }

  security_rule {
    name                       = "AllowKubernetesApi"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefixes    = concat(local.cluster_cidrs, var.data_plane_subnet_cidrs, [var.installer_subnet_cidr])
    destination_address_prefix = var.nodes_subnet_cidr
  }

  security_rule {
    name                         = "AllowClusterInternal"
    priority                     = 130
    direction                    = "Inbound"
    access                       = "Allow"
    protocol                     = "*"
    source_port_range            = "*"
    destination_port_ranges      = ["53", "10250", "4240", "8472"] # DNS, kubelet, Cilium health
    source_address_prefixes      = local.cluster_cidrs
    destination_address_prefixes = local.cluster_cidrs
  }

  security_rule {
    name                       = "DenyVnetInbound"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "VirtualNetwork"
  }

  # --- Outbound ---
  security_rule {
    name                                  = "AllowWorkersToLoopEgressGateway"
    priority                              = 100
    direction                             = "Outbound"
    access                                = "Allow"
    protocol                              = "Tcp"
    source_port_range                     = "*"
    destination_port_range                = "4002"
    source_application_security_group_ids = [azurerm_application_security_group.workers.id]
    destination_address_prefix            = var.loop_egress_gateway_ip
  }

  security_rule {
    name                         = "AllowClusterInternal"
    priority                     = 110
    direction                    = "Outbound"
    access                       = "Allow"
    protocol                     = "*"
    source_port_range            = "*"
    destination_port_ranges      = ["53", "443", "9400", "10250", "4240", "8472"]
    source_address_prefixes      = local.cluster_cidrs
    destination_address_prefixes = local.cluster_cidrs
  }

  security_rule {
    name                       = "AllowInstallerToKubernetesApi"
    priority                   = 115
    direction                  = "Outbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = var.installer_subnet_cidr
    destination_address_prefix = var.nodes_subnet_cidr
  }

  # Key Vault and checkpoint storage private endpoints.
  security_rule {
    name                       = "AllowPrivateEndpoints"
    priority                   = 120
    direction                  = "Outbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefixes    = concat(local.cluster_cidrs, [var.installer_subnet_cidr])
    destination_address_prefix = var.private_endpoint_subnet_cidr
  }

  # Image registries, Entra ID, ARM, get.helm.sh and the chart bucket.
  security_rule {
    name                       = "AllowPublicInternet"
    priority                   = 130
    direction                  = "Outbound"
    access                     = "Allow"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "Internet"
  }

  security_rule {
    name                       = "DenyVnetOutbound"
    priority                   = 4000
    direction                  = "Outbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "VirtualNetwork"
  }
}

resource "azurerm_subnet_network_security_group_association" "nodes" {
  subnet_id                 = azurerm_subnet.nodes.id
  network_security_group_id = azurerm_network_security_group.sandbox.id
}

resource "azurerm_subnet_network_security_group_association" "installer" {
  subnet_id                 = azurerm_subnet.installer.id
  network_security_group_id = azurerm_network_security_group.sandbox.id
}

# AKS needs to join nodes and the API endpoint to the subnet and manage the
# outbound load balancer.
resource "azurerm_role_assignment" "cluster_network" {
  scope                = azurerm_subnet.nodes.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.cluster.principal_id
  principal_type       = "ServicePrincipal"
}
