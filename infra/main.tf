locals {
  name_prefix = "apple-demo"
}

resource "azurerm_resource_group" "lab" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

resource "azurerm_container_registry" "apple" {
  name                = var.acr_name
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = var.tags
}

resource "azurerm_kubernetes_cluster" "apple" {
  name                = var.aks_name
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  dns_prefix          = var.dns_prefix
  sku_tier            = "Free"

  # Allow Azure to select the recommended supported Kubernetes version
  # when the cluster is created. Pin a minor version for controlled environments.

  default_node_pool {
    name                         = "system"
    node_count                   = 1
    vm_size                      = var.system_node_vm_size
    os_sku                       = "Ubuntu"
    only_critical_addons_enabled = true
  }

  # Explicitly use manually managed node pools rather than AKS Node Auto-Provisioning.
  node_provisioning_profile {
    mode = "Manual"
  }

  identity {
    type = "SystemAssigned"
  }

  role_based_access_control_enabled = true
  local_account_disabled            = true

  azure_active_directory_role_based_access_control {
    tenant_id          = data.azurerm_client_config.current.tenant_id
    azure_rbac_enabled = true
  }

  tags = var.tags
}

resource "azurerm_kubernetes_cluster_node_pool" "apple" {
  name                  = "apple"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.apple.id
  vm_size               = var.app_node_vm_size
  node_count            = 1
  mode                  = "User"
  os_type               = "Linux"
  os_sku                = "Ubuntu"
  node_labels = {
    workload = "apple"
  }
  tags = var.tags
}

# AKS kubelet identity can pull images from this ACR without registry admin credentials.
resource "azurerm_role_assignment" "aks_acr_pull" {
  scope                            = azurerm_container_registry.apple.id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_kubernetes_cluster.apple.kubelet_identity[0].object_id
  skip_service_principal_aad_check = true
}

# GitHub Actions can authenticate to the registry and push application images.
resource "azurerm_role_assignment" "github_acr_push" {
  scope                            = azurerm_container_registry.apple.id
  role_definition_name             = "AcrPush"
  principal_id                     = var.github_actions_principal_object_id
  skip_service_principal_aad_check = true
}

# GitHub Actions obtains a non-admin kubeconfig from AKS.
resource "azurerm_role_assignment" "github_aks_cluster_user" {
  scope                = azurerm_kubernetes_cluster.apple.id
  role_definition_name = "Azure Kubernetes Service Cluster User Role"
  principal_id         = var.github_actions_principal_object_id
}

# Scope Kubernetes write access to the built-in default namespace for this single-app demo.
resource "azurerm_role_assignment" "github_aks_namespace_writer" {
  scope                = "${azurerm_kubernetes_cluster.apple.id}/namespaces/default"
  role_definition_name = "Azure Kubernetes Service RBAC Writer"
  principal_id         = var.github_actions_principal_object_id
}
