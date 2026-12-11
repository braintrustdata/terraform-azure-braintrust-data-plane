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

# Azure deployment scripts run the installer as a container group here.
resource "azurerm_subnet" "installer" {
  name                 = "${local.name_prefix}-sandbox-installer"
  resource_group_name  = local.vnet_resource_group_name
  virtual_network_name = var.vnet_name
  address_prefixes     = [var.installer_subnet_cidr]
  service_endpoints    = ["Microsoft.Storage"]
  # Container groups in a VNet reach the internet only through a NAT gateway.
  default_outbound_access_enabled = false

  delegation {
    name = "container-instances"
    service_delegation {
      name    = "Microsoft.ContainerInstance/containerGroups"
      actions = ["Microsoft.Network/virtualNetworks/subnets/action"]
    }
  }
}

# The installer reaches Entra ID, the Azure CLI image registry, Helm, and the
# release chart through this NAT gateway.
resource "azurerm_public_ip" "installer_nat" {
  name                = "${local.name_prefix}-sandbox-installer-nat"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

resource "azurerm_nat_gateway" "installer" {
  name                = "${local.name_prefix}-sandbox-installer"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku_name            = "Standard"
  tags                = local.common_tags
}

resource "azurerm_nat_gateway_public_ip_association" "installer" {
  nat_gateway_id       = azurerm_nat_gateway.installer.id
  public_ip_address_id = azurerm_public_ip.installer_nat.id
}

resource "azurerm_subnet_nat_gateway_association" "installer" {
  subnet_id      = azurerm_subnet.installer.id
  nat_gateway_id = azurerm_nat_gateway.installer.id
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
    source_address_prefixes    = concat(local.cluster_cidrs, [var.installer_subnet_cidr])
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
    name                         = "AllowClusterInternalOutbound"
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

  # Image registries (MCR, public ECR for guests), Entra ID, ARM, get.helm.sh,
  # the chart bucket and the installer storage account.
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
