terraform {
  required_version = ">= 1.17.2, < 1.18.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 5.16.0"
    }
  }
}

variable "bootstrap" {
  description = "runtime_iam_fixture_inputs output from the separately applied sandbox bootstrap."
  type = object({
    subscription_id      = string
    tenant_id            = string
    binding_name         = string
    location             = string
    workload_id          = string
    workload_name        = string
    runtime_role_guid    = string
    deployment_client_id = string
    deployment_principal = string
  })
}

provider "azurerm" {
  subscription_id                 = var.bootstrap.subscription_id
  tenant_id                       = var.bootstrap.tenant_id
  client_id                       = var.bootstrap.deployment_client_id
  resource_provider_registrations = "none"
  features {}
}

data "azurerm_client_config" "current" {}

# This check prevents a successful admin apply from being misreported as a
# Deployment-identity permission proof. ARM authentication must be configured
# separately; no secret, AWS JWT, or token exchange is implemented by this fixture.
resource "terraform_data" "deployment_caller" {
  lifecycle {
    precondition {
      condition     = lower(data.azurerm_client_config.current.object_id) == lower(var.bootstrap.deployment_principal)
      error_message = "Run this fixture as the bootstrapped Deployment identity, not the bootstrap administrator."
    }
  }
}

locals {
  role = jsondecode(file("${path.module}/roles/dns-reader.json"))
}

resource "azurerm_user_assigned_identity" "dns" {
  name                = "bt-${var.bootstrap.binding_name}-fixture-dns"
  resource_group_name = var.bootstrap.workload_name
  location            = var.bootstrap.location

  depends_on = [terraform_data.deployment_caller]
}

resource "azurerm_role_definition" "dns_reader" {
  role_definition_id = var.bootstrap.runtime_role_guid
  name               = "bt-${var.bootstrap.binding_name}-fixture-dns-reader"
  scope              = var.bootstrap.workload_id
  description        = local.role.description

  permissions {
    actions          = local.role.actions
    not_actions      = local.role.not_actions
    data_actions     = local.role.data_actions
    not_data_actions = local.role.not_data_actions
  }

  assignable_scopes = [var.bootstrap.workload_id]
  depends_on        = [terraform_data.deployment_caller]
}

# Native Terraform fixture; bootstrap runtime grants are not installed yet.
resource "azurerm_role_assignment" "dns_reader" {
  scope              = var.bootstrap.workload_id
  role_definition_id = azurerm_role_definition.dns_reader.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.dns.principal_id
  principal_type     = "ServicePrincipal"
}

output "runtime_identity" {
  description = "Runtime identity managed by Deployment for the experiment; no federation credential is attached."
  value = {
    id           = azurerm_user_assigned_identity.dns.id
    principal_id = azurerm_user_assigned_identity.dns.principal_id
    role_id      = azurerm_role_definition.dns_reader.role_definition_resource_id
    assignment   = azurerm_role_assignment.dns_reader.id
  }
}
