# ==============================================================================
# Outputs
# ==============================================================================

# ------------------------------------------------------------------------------
# Workspace
# ------------------------------------------------------------------------------

output "workspace_url" {
  description = "Databricks workspace URL"
  value       = "https://${azurerm_databricks_workspace.shared.workspace_url}"
}

output "workspace_id" {
  description = "Databricks workspace ID"
  value       = azurerm_databricks_workspace.shared.workspace_id
}

output "workspace_resource_id" {
  description = "Azure resource ID of the Databricks workspace"
  value       = azurerm_databricks_workspace.shared.id
}

# ------------------------------------------------------------------------------
# Networking
# ------------------------------------------------------------------------------

output "vnet_id" {
  description = "VNet resource ID"
  value       = azurerm_virtual_network.main.id
}

output "vnet_cidr" {
  description = "VNet CIDR block"
  value       = local.vnet_cidr
}

output "public_subnet_id" {
  description = "Public subnet ID (host subnet)"
  value       = azurerm_subnet.public.id
}

output "private_subnet_id" {
  description = "Private subnet ID (container subnet)"
  value       = azurerm_subnet.private.id
}

output "nat_gateway_ip" {
  description = "NAT Gateway public IP (if enabled)"
  value       = var.enable_nat_gateway ? azurerm_public_ip.nat[0].ip_address : "N/A - NAT Gateway not enabled"
}

# ------------------------------------------------------------------------------
# Unity Catalog
# ------------------------------------------------------------------------------

output "metastore_id" {
  description = "Unity Catalog metastore ID"
  value       = var.create_metastore ? databricks_metastore.main[0].id : var.existing_metastore_id
}

output "entity_catalogs" {
  description = "Map of entity catalogs created with their dedicated storage"
  value = {
    for key, catalog in databricks_catalog.entity :
    key => {
      name            = catalog.name
      id              = catalog.id
      storage_account = azurerm_storage_account.catalog[key].name
      storage_root    = "abfss://${azurerm_storage_container.catalog[key].name}@${azurerm_storage_account.catalog[key].name}.dfs.core.windows.net/"
    }
  }
}

# ------------------------------------------------------------------------------
# Cluster Policies
# ------------------------------------------------------------------------------

output "entity_interactive_policies" {
  description = "Map of entity interactive cluster policy IDs"
  value = {
    for key, policy in databricks_cluster_policy.entity_interactive :
    key => {
      name = policy.name
      id   = policy.policy_id
    }
  }
}

output "entity_job_policies" {
  description = "Map of entity job cluster policy IDs"
  value = {
    for key, policy in databricks_cluster_policy.entity_jobs :
    key => {
      name = policy.name
      id   = policy.policy_id
    }
  }
}

# ------------------------------------------------------------------------------
# SQL Warehouses
# ------------------------------------------------------------------------------

output "entity_sql_warehouses" {
  description = "Map of entity SQL warehouse IDs"
  value = {
    for key, wh in databricks_sql_endpoint.entity :
    key => {
      name = wh.name
      id   = wh.id
    }
  }
}

# ------------------------------------------------------------------------------
# Tags Summary
# ------------------------------------------------------------------------------

output "workspace_tags" {
  description = "Tags applied to the workspace and all Azure resources"
  value       = local.workspace_tags
}

output "entity_tag_mapping" {
  description = "Entity to tag mapping for chargeback reference"
  value = {
    for key, entity in var.entities :
    upper(key) => {
      full_name  = entity.full_name
      cost_center = entity.cost_center
      managed_by  = entity.managed_by
    }
  }
}
