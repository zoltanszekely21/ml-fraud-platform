# AKS cluster with four node pools sized for the platform's workloads.
# Workload Identity and OIDC issuer enabled to allow pod-level Azure AD federation.

resource "azurerm_kubernetes_cluster" "this" {
  name                = "aks-${var.env}-${var.region_short}"
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = "aks-${var.env}"
  kubernetes_version  = var.kubernetes_version
  tags                = var.tags

  oidc_issuer_enabled       = true
  workload_identity_enabled = true
  azure_policy_enabled      = true
  role_based_access_control_enabled = true

  private_cluster_enabled = true

  default_node_pool {
    name                = "system"
    vm_size             = var.system_node_pool.vm_size
    node_count          = var.system_node_pool.node_count
    vnet_subnet_id      = var.subnet_ids.aks_system
    only_critical_addons_enabled = true

    upgrade_settings {
      max_surge = "33%"
    }
  }

  identity {
    type = "SystemAssigned"
  }

  azure_active_directory_role_based_access_control {
    managed                = true
    azure_rbac_enabled     = true
    admin_group_object_ids = var.aad_admin_group_object_ids
  }

  network_profile {
    network_plugin    = "azure"
    network_policy    = "calico"
    load_balancer_sku = "standard"
    service_cidr      = "10.100.0.0/16"
    dns_service_ip    = "10.100.0.10"
  }

  oms_agent {
    log_analytics_workspace_id = var.log_analytics_workspace_id
  }
}

resource "azurerm_kubernetes_cluster_node_pool" "ml_serving" {
  name                  = "mlserving"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.this.id
  vm_size               = var.ml_serving_node_pool.vm_size
  vnet_subnet_id        = var.subnet_ids.aks_ml_serving
  enable_auto_scaling   = true
  min_count             = var.ml_serving_node_pool.min_count
  max_count             = var.ml_serving_node_pool.max_count

  node_taints = ["workload=ml-serving:NoSchedule"]
  node_labels = {
    "workload" = "ml-serving"
  }

  tags = var.tags
}

resource "azurerm_kubernetes_cluster_node_pool" "ml_batch" {
  name                  = "mlbatch"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.this.id
  vm_size               = var.ml_batch_node_pool.vm_size
  vnet_subnet_id        = var.subnet_ids.aks_ml_batch
  enable_auto_scaling   = true
  min_count             = var.ml_batch_node_pool.min_count
  max_count             = var.ml_batch_node_pool.max_count

  node_taints = ["workload=ml-batch:NoSchedule"]
  node_labels = {
    "workload" = "ml-batch"
  }

  tags = var.tags
}

resource "azurerm_kubernetes_cluster_node_pool" "llm" {
  name                  = "llm"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.this.id
  vm_size               = var.llm_node_pool.vm_size
  vnet_subnet_id        = var.subnet_ids.aks_llm
  enable_auto_scaling   = true
  min_count             = var.llm_node_pool.min_count
  max_count             = var.llm_node_pool.max_count

  node_taints = ["workload=llm:NoSchedule"]
  node_labels = {
    "workload" = "llm"
  }

  tags = var.tags
}
