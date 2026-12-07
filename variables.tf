variable "prefix" {
  description = "Prefix for resource names (resource group, plan, web app)."
  type        = string
  default     = "serviceapp"
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "canadacentral"
}

variable "sku_name" {
  description = "App Service plan SKU. Deployment slots need Standard (S1) or higher."
  type        = string
  default     = "S1"

  validation {
    condition     = !contains(["F1", "D1", "B1", "B2", "B3"], var.sku_name)
    error_message = "Deployment slots are not supported on Free, Shared or Basic SKUs. Use S1 or higher."
  }
}

variable "dotnet_version" {
  description = "The .NET runtime version for both slots. Must match the TargetFramework in apps/*/*.csproj."
  type        = string
  default     = "8.0"
}

variable "slot_name" {
  description = "Name of the non-production slot."
  type        = string
  default     = "staging"
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default = {
    purpose = "learning"
    sample  = "appservice-slots-blue-green"
  }
}
