output "resource_group_name" {
  value = azurerm_resource_group.rg.name
}

output "web_app_name" {
  description = "Name of the web app (production slot). Pass this to the scripts."
  value       = azurerm_linux_web_app.app.name
}

output "slot_name" {
  value = azurerm_linux_web_app_slot.staging.name
}

output "production_url" {
  value = "https://${azurerm_linux_web_app.app.default_hostname}"
}

output "staging_url" {
  value = "https://${azurerm_linux_web_app_slot.staging.default_hostname}"
}
