# Dev environment for the ML Fraud Platform.
# Minimal sizing, no HA, intended for engineering use only.

terraform {
  required_version = ">= 1.7.0"
  required_providers {
    azurerm = { source = "hashicorp/azurerm" version = "~> 3.110" }
    azuread = { source = "hashicorp/azuread" version = "~> 2.50" }
  }
  backend "azurerm" {
    resource_group_name  = "rg-tfstate-uat"
    storage_account_name = "tfstatemlfrauduat"
    container_name       = "tfstate"
    key                  = "envs/uat/terraform.tfstate"
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}

provider "azuread" {}

locals {
  env          = "uat"
  region_short = "weu"
  location     = "westeurope"
  common_tags = {
    environment = "uat"
    platform    = "ml-fraud"
    cost_center = var.cost_center
    owner       = "ml-platform-team"
    managed_by  = "terraform"
  }
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.env}-mlfraud"
  location = local.location
  tags     = local.common_tags
}

module "networking" {
  source              = "../../modules/networking"
  env                 = local.env
  region_short        = local.region_short
  resource_group_name = azurerm_resource_group.this.name
  location            = local.location
  tags                = local.common_tags
}

module "monitoring" {
  source              = "../../modules/monitoring"
  env                 = local.env
  region_short        = local.region_short
  resource_group_name = azurerm_resource_group.this.name
  location            = local.location
  retention_in_days   = 30
  tags                = local.common_tags
}

module "keyvault" {
  source              = "../../modules/keyvault"
  env                 = local.env
  region_short        = local.region_short
  resource_group_name = azurerm_resource_group.this.name
  location            = local.location
  tenant_id           = var.tenant_id
  tags                = local.common_tags
}

module "aks" {
  source                     = "../../modules/aks"
  env                        = local.env
  region_short               = local.region_short
  resource_group_name        = azurerm_resource_group.this.name
  location                   = local.location
  subnet_ids                 = module.networking.subnet_ids
  aad_admin_group_object_ids = var.aks_admin_group_object_ids
  log_analytics_workspace_id = module.monitoring.workspace_id
  system_node_pool     = { vm_size = "Standard_D2s_v5"  node_count = 1 }
  ml_serving_node_pool = { vm_size = "Standard_D4s_v5"  min_count = 1  max_count = 2 }
  ml_batch_node_pool   = { vm_size = "Standard_D4s_v5"  min_count = 0  max_count = 2 }
  llm_node_pool        = { vm_size = "Standard_D2s_v5"  min_count = 0  max_count = 2 }
  tags                       = local.common_tags
}

module "acr" {
  source                         = "../../modules/acr"
  env                            = local.env
  region_short                   = local.region_short
  resource_group_name            = azurerm_resource_group.this.name
  location                       = local.location
  sku                            = "Standard"
  retention_days                 = 7
  aks_kubelet_identity_object_id = module.aks.kubelet_identity.object_id
  tags                           = local.common_tags
}

module "postgres" {
  source                       = "../../modules/postgres"
  env                          = local.env
  region_short                 = local.region_short
  resource_group_name          = azurerm_resource_group.this.name
  location                     = local.location
  admin_username               = var.postgres_admin_username
  admin_password               = var.postgres_admin_password
  sku_name                     = "GP_Standard_D2s_v3"
  storage_mb                   = 65536
  zone_redundant_ha            = false
  geo_redundant_backup_enabled = false
  backup_retention_days        = 7
  delegated_subnet_id          = module.networking.subnet_ids.data_services
  private_dns_zone_id          = var.postgres_private_dns_zone_id
  tags                         = local.common_tags
}

module "redis" {
  source              = "../../modules/redis"
  env                 = local.env
  region_short        = local.region_short
  resource_group_name = azurerm_resource_group.this.name
  location            = local.location
  capacity            = 0
  family              = "C"
  sku_name            = "Standard"
  tags                = local.common_tags
}

module "storage" {
  source              = "../../modules/storage"
  env                 = local.env
  region_short        = local.region_short
  resource_group_name = azurerm_resource_group.this.name
  location            = local.location
  replication_type    = "LRS"
  tags                = local.common_tags
}

module "event_hubs" {
  source              = "../../modules/event-hubs"
  env                 = local.env
  region_short        = local.region_short
  resource_group_name = azurerm_resource_group.this.name
  location            = local.location
  eh_sku              = "Basic"
  eh_capacity         = 1
  partition_count     = 2
  tags                = local.common_tags
}

module "openai" {
  source                           = "../../modules/openai"
  env                              = local.env
  region_short                     = local.region_short
  resource_group_name              = azurerm_resource_group.this.name
  location                         = local.location
  gpt_capacity_tpm_thousands       = 50
  embedding_capacity_tpm_thousands = 30
  tags                             = local.common_tags
}

module "ai_search" {
  source              = "../../modules/ai-search"
  env                 = local.env
  region_short        = local.region_short
  resource_group_name = azurerm_resource_group.this.name
  location            = local.location
  sku                 = "basic"
  replica_count       = 1
  partition_count     = 1
  tags                = local.common_tags
}
