resource "azurerm_search_service" "this" {
  name                = "srch-${var.env}-mlfraud-${var.region_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.sku
  replica_count       = var.replica_count
  partition_count     = var.partition_count
  semantic_search_sku = "standard"
  public_network_access_enabled = false
  identity { type = "SystemAssigned" }
  tags = var.tags
}
