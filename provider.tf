terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "5.15.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# `provider` is a TOP-LEVEL block - it does not nest inside `terraform`.
# The azurerm provider requires a `features` block, even when it is empty.
provider "azurerm" {
  features {}
}