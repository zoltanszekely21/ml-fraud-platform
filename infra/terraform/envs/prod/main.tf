# Production environment for the ML Fraud Platform.
# Brings together all modules with production-grade settings.

terraform {
  required_version = ">= 1.7.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.110"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 2.50"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  backend "azurerm" {
    resource_group_name  = "rg-tfstate-prod"
    storage_account_name = "tfstatemlfraudprod"
    container_name       = "tfstate"
    key                  = "envs/prod/terraform.tfstate"
  }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy = false
      recover_soft_deleted_key_vaults = true
    }
  }
  subscription_id = var.subscription_id
}

provider "azuread" {}

locals {
  env          = "prod"
  region_short = "weu"
  location     = "westeurope"

  common_tags = {
    environment = "prod"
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
  retention_in_days   = 90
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
  source                       = "../../modules/aks"
  env                          = local.env
  region_short                 = local.region_short
  resource_group_name          = azurerm_resource_group.this.name
  location                     = local.location
  subnet_ids                   = module.networking.subnet_ids
  aad_admin_group_object_ids   = var.aks_admin_group_object_ids
  log_analytics_workspace_id   = module.monitoring.workspace_id

  system_node_pool = {
    vm_size    = "Standard_D4s_v5"
    node_count = 3
  }
  ml_serving_node_pool = {
    vm_size   = "Standard_D8s_v5"
    min_count = 2
    max_count = 10
  }
  ml_batch_node_pool = {
    vm_size   = "Standard_D8s_v5"
    min_count = 0
    max_count = 5
  }
  llm_node_pool = {
    vm_size   = "Standard_D4s_v5"
    min_count = 1
    max_count = 5
  }

  tags = local.common_tags
}

module "acr" {
  source                         = "../../modules/acr"
  env                            = local.env
  region_short                   = local.region_short
  resource_group_name            = azurerm_resource_group.this.name
  location                       = local.location
  sku                            = "Premium"
  georeplication_locations       = ["northeurope"]
  retention_days                 = 90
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
  sku_name                     = "GP_Standard_D4s_v3"
  storage_mb                   = 524288
  zone_redundant_ha            = true
  geo_redundant_backup_enabled = true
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
  capacity            = 2
  family              = "P"
  sku_name            = "Premium"
  subnet_id           = module.networking.subnet_ids.data_services
  tags                = local.common_tags
}

module "storage" {
  source              = "../../modules/storage"
  env                 = local.env
  region_short        = local.region_short
  resource_group_name = azurerm_resource_group.this.name
  location            = local.location
  replication_type    = "RAGZRS"
  tags                = local.common_tags
}

module "event_hubs" {
  source              = "../../modules/event-hubs"
  env                 = local.env
  region_short        = local.region_short
  resource_group_name = azurerm_resource_group.this.name
  location            = local.location
  eh_sku              = "Standard"
  eh_capacity         = 2
  partition_count     = 8
  tags                = local.common_tags
}

module "openai" {
  source                          = "../../modules/openai"
  env                             = local.env
  region_short                    = local.region_short
  resource_group_name             = azurerm_resource_group.this.name
  location                        = local.location
  gpt_capacity_tpm_thousands      = 200
  embedding_capacity_tpm_thousands = 100
  tags                            = local.common_tags
}

module "ai_search" {
  source              = "../../modules/ai-search"
  env                 = local.env
  region_short        = local.region_short
  resource_group_name = azurerm_resource_group.this.name
  location            = local.location
  sku                 = "standard"
  replica_count       = 2
  partition_count     = 1
  tags                = local.common_tags
}
