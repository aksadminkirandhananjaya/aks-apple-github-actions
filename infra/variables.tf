variable "subscription_id" {
  description = "Azure subscription ID used for this deployment."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F-]{36}$", var.subscription_id))
    error_message = "subscription_id must be a GUID-formatted Azure subscription ID."
  }
}

variable "location" {
  description = "Azure region for the AKS cluster, ACR, and resource group."
  type        = string
  default     = "East US"
}

variable "resource_group_name" {
  description = "Resource group name for the lab."
  type        = string
  default     = "rg-aks-apple-demo"
}

variable "aks_name" {
  description = "AKS cluster name."
  type        = string
  default     = "aks-apple-demo"
}

variable "dns_prefix" {
  description = "DNS prefix for the AKS-managed API server endpoint."
  type        = string
  default     = "aks-apple-demo"
}

variable "acr_name" {
  description = "Globally unique ACR name. Only letters and numbers; 5-50 characters."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9]{5,50}$", var.acr_name))
    error_message = "acr_name must contain 5-50 alphanumeric characters only."
  }
}

variable "github_actions_principal_object_id" {
  description = "Object ID of the GitHub Actions service principal, not its application/client ID."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F-]{36}$", var.github_actions_principal_object_id))
    error_message = "github_actions_principal_object_id must be a GUID-formatted service-principal object ID."
  }
}

variable "system_node_vm_size" {
  description = "VM size for the AKS system node pool. System pools require at least 4 vCPUs under current AKS guidance."
  type        = string
  default     = "Standard_D4alds_v7"
}

variable "app_node_vm_size" {
  description = "Preferred VM size for the AKS application node pool."
  type        = string
  default     = "Standard_D2alds_v7"
}

variable "tags" {
  description = "Tags applied to Azure resources."
  type        = map(string)
  default = {
    environment = "learning"
    managed_by  = "terraform"
    project     = "aks-apple-github-actions"
  }
}
