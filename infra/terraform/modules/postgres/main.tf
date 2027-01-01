# Postgres Flexible Server for MLflow tracking, feature store offline tier,
# audit metadata, and investigations.

resource "azurerm_postgresql_flexible_server" "this" {
  name                   = "pg-${var.env}-mlfraud-${var.region_short}"
  resource_group_name    = var.resource_group_name
  location               = var.location
  version                = var.postgres_version
  administrator_login    = var.admin_username
  administrator_password = var.admin_password
  sku_name               = var.sku_name
  storage_mb             = var.storage_mb
  backup_retention_days  = var.backup_retention_days
  geo_redundant_backup_enabled = var.geo_redundant_backup_enabled

  dynamic "high_availability" {
    for_each = var.zone_redundant_ha ? [1] : []
    content {
      mode = "ZoneRedundant"
    }
  }

  delegated_subnet_id = var.delegated_subnet_id
  private_dns_zone_id = var.private_dns_zone_id

  tags = var.tags
}

resource "azurerm_postgresql_flexible_server_database" "databases" {
  for_each  = toset(var.databases)
  name      = each.key
  server_id = azurerm_postgresql_flexible_server.this.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# Required extensions enabled at server-parameter level
resource "azurerm_postgresql_flexible_server_configuration" "extensions" {
  name      = "azure.extensions"
  server_id = azurerm_postgresql_flexible_server.this.id
  value     = "PG_STAT_STATEMENTS,PG_TRGM,UUID-OSSP"
}
