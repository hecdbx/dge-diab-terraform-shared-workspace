# ==============================================================================
# DGE DIAB 2.0 - Shared Workspace for Small Entities
# Variables Configuration
# ==============================================================================

# ------------------------------------------------------------------------------
# General
# ------------------------------------------------------------------------------

variable "project_name" {
  description = "Project name used as prefix for all resources"
  type        = string
  default     = "dge-diab"
}

variable "location" {
  description = "Azure region for all resources"
  type        = string
  default     = "uaenorth"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "prod"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

# ------------------------------------------------------------------------------
# Entities - the core parameterization
# Each entity gets: catalog, cluster policies, budget policy, tags
# ------------------------------------------------------------------------------

variable "entities" {
  description = "Map of government entities sharing this workspace. Each entity gets isolated catalogs, policies, and tags."
  type = map(object({
    full_name           = string
    cost_center         = string
    managed_by          = optional(string, "DGE-IT")
    data_classification = optional(string, "Internal")
    owner_email         = optional(string, "")
    # Compute limits per entity
    max_cluster_workers  = optional(number, 4)
    max_dbus_per_hour    = optional(number, 50)
    auto_terminate_mins  = optional(number, 30)
    spot_percentage      = optional(number, 70)
    # Serverless budget (monthly DBUs)
    serverless_budget_dbus = optional(number, 10000)
    # Whether to create a SQL warehouse for this entity
    create_sql_warehouse = optional(bool, true)
    sql_warehouse_size   = optional(string, "2X-Small")
  }))

  default = {
    "qcc" = {
      full_name           = "Quality and Conformity Council"
      cost_center         = "CC-QCC-2026"
      managed_by          = "Artefact"
      owner_email         = ""
      max_cluster_workers = 4
    }
    "cma" = {
      full_name           = "Civil and Municipal Affairs"
      cost_center         = "CC-CMA-2026"
      managed_by          = "Artefact"
      owner_email         = ""
      max_cluster_workers = 4
    }
    "admo" = {
      full_name           = "Abu Dhabi Media Office"
      cost_center         = "CC-ADMO-2026"
      managed_by          = "Artefact"
      owner_email         = ""
      max_cluster_workers = 4
    }
    "adafsa" = {
      full_name           = "Abu Dhabi Agriculture and Food Safety Authority"
      cost_center         = "CC-ADAFSA-2026"
      managed_by          = "Artefact"
      owner_email         = ""
      max_cluster_workers = 4
    }
  }
}

# ------------------------------------------------------------------------------
# Networking
# ------------------------------------------------------------------------------

variable "vnet_address_space" {
  description = "Address space for the VNet. Use /16 for large deployments, /24 for small."
  type        = string
  default     = "/16"

  validation {
    condition     = contains(["/16", "/24"], var.vnet_address_space)
    error_message = "VNet size must be /16 or /24."
  }
}

variable "vnet_cidr_prefix" {
  description = "First two or three octets of the VNet CIDR (e.g., '10.0' for /16 or '10.0.1' for /24)"
  type        = string
  default     = "10.0"
}

variable "enable_no_public_ip" {
  description = "Enable Secure Cluster Connectivity (No Public IP). Recommended for production."
  type        = bool
  default     = true
}

variable "enable_private_link" {
  description = "Enable Azure Private Link for the workspace (front-end and back-end)"
  type        = bool
  default     = true
}

variable "enable_nat_gateway" {
  description = "Enable NAT Gateway for stable egress IPs"
  type        = bool
  default     = true
}

variable "nsg_mode" {
  description = "NSG management mode: 'databricks' (auto-managed) or 'custom' (user-managed with required rules)"
  type        = string
  default     = "databricks"

  validation {
    condition     = contains(["databricks", "custom"], var.nsg_mode)
    error_message = "NSG mode must be 'databricks' or 'custom'."
  }
}

# ------------------------------------------------------------------------------
# Databricks Workspace
# ------------------------------------------------------------------------------

variable "databricks_sku" {
  description = "Databricks workspace SKU. Premium required for Unity Catalog."
  type        = string
  default     = "premium"

  validation {
    condition     = contains(["premium", "trial"], var.databricks_sku)
    error_message = "SKU must be 'premium' (recommended) or 'trial'."
  }
}

variable "databricks_managed_rg_name" {
  description = "Name of the managed resource group created by Databricks. Leave empty for auto-generated."
  type        = string
  default     = ""
}

# ------------------------------------------------------------------------------
# Unity Catalog
# ------------------------------------------------------------------------------

variable "create_metastore" {
  description = "Whether to create a new Unity Catalog metastore. Set false if metastore already exists."
  type        = bool
  default     = false
}

variable "existing_metastore_id" {
  description = "ID of existing UC metastore to bind workspace to. Required if create_metastore is false."
  type        = string
  default     = ""
}

variable "metastore_storage_account_name" {
  description = "Storage account name for UC metastore managed storage (only if create_metastore is true)"
  type        = string
  default     = "stdgemetastore"
}

variable "create_entity_catalogs" {
  description = "Whether to create per-entity catalogs in Unity Catalog"
  type        = bool
  default     = true
}

variable "catalog_environments" {
  description = "List of environments to create catalogs for (e.g., ['dev', 'prod'] creates entity_dev and entity_prod catalogs)"
  type        = list(string)
  default     = ["dev", "prod"]
}

# ------------------------------------------------------------------------------
# Cluster Policies
# ------------------------------------------------------------------------------

variable "allowed_node_types" {
  description = "List of allowed VM node types for clusters"
  type        = list(string)
  default = [
    "Standard_DS3_v2",
    "Standard_DS4_v2",
    "Standard_DS5_v2",
    "Standard_E4ds_v4",
    "Standard_E8ds_v4",
    "Standard_E16ds_v4"
  ]
}

variable "default_dbr_version" {
  description = "Default Databricks Runtime version for cluster policies"
  type        = string
  default     = "15.4.x-scala2.12"
}

variable "enforce_photon" {
  description = "Whether to enforce Photon on all clusters"
  type        = bool
  default     = true
}

variable "data_access_mode" {
  description = "Default data access mode for clusters: 'USER_ISOLATION' (shared) or 'SINGLE_USER'"
  type        = string
  default     = "USER_ISOLATION"

  validation {
    condition     = contains(["USER_ISOLATION", "SINGLE_USER"], var.data_access_mode)
    error_message = "Data access mode must be 'USER_ISOLATION' or 'SINGLE_USER'."
  }
}

# ------------------------------------------------------------------------------
# Tags - Global defaults applied to all resources
# ------------------------------------------------------------------------------

variable "global_tags" {
  description = "Global tags applied to all Azure resources. Entity-specific tags are added automatically."
  type        = map(string)
  default = {
    Initiative = "DIAB-Shared"
    Platform   = "Databricks"
    IaC        = "Terraform"
  }
}

variable "mandatory_tag_keys" {
  description = "Tag keys that must be present on all resources. Used for Azure Policy enforcement."
  type        = list(string)
  default     = ["Entity", "CostCenter", "Environment", "ManagedBy"]
}

variable "enforce_tags_with_azure_policy" {
  description = "Whether to create Azure Policies that deny resource creation without mandatory tags"
  type        = bool
  default     = true
}

# ------------------------------------------------------------------------------
# Monitoring & Alerts
# ------------------------------------------------------------------------------

variable "create_azure_budgets" {
  description = "Whether to create Azure Budget resources with alerts per entity"
  type        = bool
  default     = false
}

variable "budget_alert_email" {
  description = "Email address for budget alert notifications"
  type        = string
  default     = "asharaff.mogal@dge.gov.ae"
}

variable "monthly_budget_usd" {
  description = "Default monthly budget per entity in USD (used if create_azure_budgets is true)"
  type        = number
  default     = 5000
}
