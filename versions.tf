# ==============================================================================
# Provider versions and backend configuration
# ==============================================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.60"
    }
  }

  # Uncomment and configure for remote state
  # backend "azurerm" {
  #   resource_group_name  = "rg-terraform-state"
  #   storage_account_name = "stdgebtfstate"
  #   container_name       = "tfstate"
  #   key                  = "shared-workspace.tfstate"
  # }
}

provider "azurerm" {
  features {}
}

# Account-level provider for Unity Catalog operations
provider "databricks" {
  alias      = "account"
  host       = "https://accounts.azuredatabricks.net"
  account_id = var.databricks_account_id
}

# Workspace-level provider - configured after workspace creation
provider "databricks" {
  alias = "workspace"
  host  = azurerm_databricks_workspace.shared.workspace_url
}
