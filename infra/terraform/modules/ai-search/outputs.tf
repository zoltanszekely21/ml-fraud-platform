output "search_service_id" { value = azurerm_search_service.this.id }
output "search_endpoint"   { value = "https://${azurerm_search_service.this.name}.search.windows.net" }
