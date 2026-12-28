# AzureRM does not expose these managed ingress settings. AKS operations cannot
# overlap, so complete node pools and the storage extension before this update.
# Keep the resource while disabling: deleting an AzAPI update does not undo it.
resource "azapi_update_resource" "gateway_api" {
  count = var.gateway_api_enabled != null ? 1 : 0

  type        = "Microsoft.ContainerService/managedClusters@2026-03-01"
  resource_id = azurerm_kubernetes_cluster.aks.id
  body = {
    properties = {
      ingressProfile = {
        gatewayAPI = { installation = "Standard" }
        webAppRouting = {
          gatewayAPIImplementations = {
            appRoutingIstio = { mode = var.gateway_api_enabled ? "Enabled" : "Disabled" }
          }
        }
      }
    }
  }
  response_export_values = []

  timeouts {
    create = "30m"
    update = "30m"
    read   = "5m"
  }

  depends_on = [azurerm_kubernetes_cluster_extension.container_storage]
}
