resource "azurerm_redis_cache" "this" {
  name                = "redis-${var.env}-mlfraud-${var.region_short}"
  location            = var.location
  resource_group_name = var.resource_group_name
  capacity            = var.capacity
  family              = var.family
  sku_name            = var.sku_name
  enable_non_ssl_port = false
  minimum_tls_version = "1.2"

  subnet_id = var.sku_name == "Premium" ? var.subnet_id : null

  redis_configuration {
    maxmemory_policy = "allkeys-lru"
    rdb_backup_enabled = var.sku_name == "Premium" ? true : false
    rdb_backup_frequency = var.sku_name == "Premium" ? 60 : null
    rdb_backup_max_snapshot_count = var.sku_name == "Premium" ? 1 : null
    rdb_storage_connection_string = var.sku_name == "Premium" ? var.rdb_storage_connection_string : null
  }

  tags = var.tags
}
