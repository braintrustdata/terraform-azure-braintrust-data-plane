output "kube_config" {
  value     = azurerm_kubernetes_cluster.aks.kube_config_raw
  sensitive = true
}

output "cluster_name" {
  value = azurerm_kubernetes_cluster.aks.name
}

output "aks_identity_client_id" {
  value = azurerm_user_assigned_identity.aks_identity.client_id
}

output "aks_identity_object_id" {
  value = azurerm_user_assigned_identity.aks_identity.principal_id
}

output "workload_identity_client_id" {
  value       = azurerm_user_assigned_identity.braintrust_service_account.client_id
  description = "The client ID of the Braintrust workload identity (used in Kubernetes service accounts)"
}

output "workload_identity_principal_id" {
  value       = azurerm_user_assigned_identity.braintrust_service_account.principal_id
  description = "The principal ID of the Braintrust workload identity"
}

output "oidc_issuer_url" {
  value       = azurerm_kubernetes_cluster.aks.oidc_issuer_url
  description = "OIDC issuer of the AKS cluster, for Workload Identity federated credentials"
}

output "cluster_id" {
  value       = azurerm_kubernetes_cluster.aks.id
  description = "AKS resource ID for separately managed Azure role assignments."
}

output "kubernetes" {
  description = "AKS provider connection fields only. Authenticate separately using Entra or another configured Kubernetes credential flow."
  value = try({
    host                   = azurerm_kubernetes_cluster.aks.kube_config[0].host
    cluster_ca_certificate = azurerm_kubernetes_cluster.aks.kube_config[0].cluster_ca_certificate
  }, null)
  sensitive = true
}

output "workload_placement" {
  description = "Node selectors for the module-managed application pools."
  value = {
    services   = { "kubernetes.azure.com/agentpool" = azurerm_kubernetes_cluster_node_pool.services.name }
    brainstore = { "kubernetes.azure.com/agentpool" = azurerm_kubernetes_cluster_node_pool.brainstore.name }
  }
}

output "gateway_api" {
  description = "Configured managed Gateway API mode, after the ARM update completes. Verify live CRDs and GatewayClass before application deployment. Null when unmanaged."
  depends_on  = [azapi_update_resource.gateway_api]
  value = var.gateway_api_enabled == null ? null : {
    enabled            = var.gateway_api_enabled
    gateway_class_name = "approuting-istio"
  }
}
