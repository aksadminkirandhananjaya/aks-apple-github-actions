output "resource_group_name" {
  description = "Resource group containing the lab infrastructure."
  value       = azurerm_resource_group.lab.name
}

output "aks_name" {
  description = "AKS cluster name."
  value       = azurerm_kubernetes_cluster.apple.name
}

output "aks_id" {
  description = "AKS cluster resource ID."
  value       = azurerm_kubernetes_cluster.apple.id
}

output "acr_name" {
  description = "Azure Container Registry name."
  value       = azurerm_container_registry.apple.name
}

output "acr_login_server" {
  description = "ACR login server used to tag and push the application image."
  value       = azurerm_container_registry.apple.login_server
}

output "system_node_vm_size" {
  description = "VM size used by the AKS system node pool."
  value       = var.system_node_vm_size
}

output "app_node_vm_size" {
  description = "VM size used by the AKS application node pool."
  value       = var.app_node_vm_size
}
