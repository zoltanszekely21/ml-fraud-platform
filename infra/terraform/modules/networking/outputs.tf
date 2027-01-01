output "vnet_id" {
  value = azurerm_virtual_network.this.id
}

output "vnet_name" {
  value = azurerm_virtual_network.this.name
}

output "subnet_ids" {
  value = {
    aks_system     = azurerm_subnet.aks_system.id
    aks_ml_serving = azurerm_subnet.aks_ml_serving.id
    aks_ml_batch   = azurerm_subnet.aks_ml_batch.id
    aks_llm        = azurerm_subnet.aks_llm.id
    data_services  = azurerm_subnet.data_services.id
    ai_services    = azurerm_subnet.ai_services.id
  }
}
