resource "azurerm_eventhub_namespace" "this" {
  name                = "ehns-${var.env}-mlfraud-${var.region_short}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = var.eh_sku
  capacity            = var.eh_capacity

  kafka_enabled = true
  public_network_access_enabled = false

  tags = var.tags
}

resource "azurerm_eventhub" "hubs" {
  for_each            = toset(var.eventhubs)
  name                = each.key
  namespace_name      = azurerm_eventhub_namespace.this.name
  resource_group_name = var.resource_group_name
  partition_count     = var.partition_count
  message_retention   = var.message_retention_days
}

resource "azurerm_servicebus_namespace" "this" {
  name                = "sb-${var.env}-mlfraud-${var.region_short}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = var.sb_sku
  tags                = var.tags
}

resource "azurerm_servicebus_topic" "topics" {
  for_each     = toset(var.servicebus_topics)
  name         = each.key
  namespace_id = azurerm_servicebus_namespace.this.id
}
