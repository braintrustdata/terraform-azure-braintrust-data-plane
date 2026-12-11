# Preserve the original single-plane bootstrap addresses and state backend.
moved {
  from = azurerm_resource_group.workload
  to   = azurerm_resource_group.workload["default"]
}
moved {
  from = azurerm_role_assignment.infrastructure
  to   = azurerm_role_assignment.infrastructure["default"]
}
moved {
  from = azurerm_storage_container.state
  to   = azurerm_storage_container.state["default"]
}
moved {
  from = azurerm_role_assignment.state
  to   = azurerm_role_assignment.state["default"]
}
