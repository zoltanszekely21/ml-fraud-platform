# Virtual Network for the ML Fraud Platform.
# Subnets are sized for AKS node pools (system, ml-serving, ml-batch, llm)
# plus data and AI services with private endpoints.

resource "azurerm_virtual_network" "this" {
  name                = "vnet-${var.env}-${var.region_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [var.vnet_cidr]
  tags                = var.tags
}

resource "azurerm_subnet" "aks_system" {
  name                 = "snet-aks-system"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.subnet_cidrs.aks_system]
}

resource "azurerm_subnet" "aks_ml_serving" {
  name                 = "snet-aks-ml-serving"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.subnet_cidrs.aks_ml_serving]
}

resource "azurerm_subnet" "aks_ml_batch" {
  name                 = "snet-aks-ml-batch"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.subnet_cidrs.aks_ml_batch]
}

resource "azurerm_subnet" "aks_llm" {
  name                 = "snet-aks-llm"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.subnet_cidrs.aks_llm]
}

resource "azurerm_subnet" "data_services" {
  name                 = "snet-data-services"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.subnet_cidrs.data_services]
  service_endpoints    = ["Microsoft.Storage", "Microsoft.KeyVault"]

  private_endpoint_network_policies = "Disabled"
}

resource "azurerm_subnet" "ai_services" {
  name                 = "snet-ai-services"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.subnet_cidrs.ai_services]

  private_endpoint_network_policies = "Disabled"
}

resource "azurerm_network_security_group" "default_deny" {
  name                = "nsg-${var.env}-default-deny"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  # Default-deny ingress; explicit allows added at the subnet/route level
}
