resource "azurerm_container_registry" "this" {
  name                = "acr${var.env}mlfraud${var.region_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.sku
  admin_enabled       = false

  public_network_access_enabled = false

  dynamic "georeplications" {
    for_each = var.georeplication_locations
    content {
      location                = georeplications.value
      zone_redundancy_enabled = true
    }
  }

  identity { type = "SystemAssigned" }

  retention_policy {
    enabled = true
    days    = var.retention_days
  }

  trust_policy {
    enabled = true
  }

  tags = var.tags
}

resource "azurerm_role_assignment" "aks_acr_pull" {
  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPull"
  principal_id         = var.aks_kubelet_identity_object_id
}
