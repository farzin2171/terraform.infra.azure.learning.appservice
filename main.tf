# -----------------------------------------------------------------------------
# Azure App Service - deployment slots + blue/green swap sample
#
#   production slot  -> the "live" site (starts as BLUE)
#   staging slot     -> where the next version is deployed (starts as GREEN)
#
# Terraform builds the infrastructure only. Application code is deployed and
# swapped with the scripts in ./scripts (see README.md).
# -----------------------------------------------------------------------------

# Web app names are global in Azure (<name>.azurewebsites.net), so add a suffix.
resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

locals {
  app_name = "${var.prefix}-${random_string.suffix.result}"

  # Settings applied to BOTH slots. Warm-up settings make the swap wait for
  # /health to return 200 on the source slot before traffic is redirected.
  common_app_settings = {
    WEBSITE_SWAP_WARMUP_PING_PATH     = "/health"
    WEBSITE_SWAP_WARMUP_PING_STATUSES = "200"
  }
}

resource "azurerm_resource_group" "rg" {
  name     = "${var.prefix}-rg"
  location = var.location
  tags     = var.tags
}

# Slots require Standard (S1) or higher. Free/Basic plans do not support them.
resource "azurerm_service_plan" "asp" {
  name                = "${var.prefix}-asp"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  os_type             = "Linux"
  sku_name            = var.sku_name
  tags                = var.tags
}

# Production slot (the web app itself).
resource "azurerm_linux_web_app" "app" {
  name                = local.app_name
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  service_plan_id     = azurerm_service_plan.asp.id
  https_only          = true
  tags                = var.tags

  site_config {
    always_on                         = true # required for warm-up / health checks on S1+
    health_check_path                 = "/health"
    health_check_eviction_time_in_min = 5 # remove an unhealthy instance after 5 min (allowed 2-10)

    application_stack {
      dotnet_version = var.dotnet_version
    }
  }

  app_settings = merge(local.common_app_settings, {
    SLOT_NAME = "production"
  })

  # Sticky settings stay with the SLOT during a swap instead of moving with the
  # code. SLOT_NAME describes the slot, not the app, so it must not travel.
  sticky_settings {
    app_setting_names = ["SLOT_NAME"]
  }
}

# Staging slot - shares the same App Service plan (and therefore the same VM).
resource "azurerm_linux_web_app_slot" "staging" {
  name           = var.slot_name
  app_service_id = azurerm_linux_web_app.app.id
  https_only     = true
  tags           = var.tags

  site_config {
    always_on                         = true
    health_check_path                 = "/health"
    health_check_eviction_time_in_min = 5 # remove an unhealthy instance after 5 min (allowed 2-10)

    application_stack {
      dotnet_version = var.dotnet_version
    }
  }

  app_settings = merge(local.common_app_settings, {
    SLOT_NAME = var.slot_name
  })
}
