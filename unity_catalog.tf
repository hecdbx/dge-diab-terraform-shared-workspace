# ==============================================================================
# Unity Catalog - Metastore binding + per-entity catalogs
# ==============================================================================

# ------------------------------------------------------------------------------
# Metastore (optional - only if creating a new one)
# ------------------------------------------------------------------------------

resource "azurerm_storage_account" "metastore" {
  count                    = var.create_metastore ? 1 : 0
  name                     = var.metastore_storage_account_name
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "GRS"
  is_hns_enabled           = true # Required for Unity Catalog
  tags                     = local.workspace_tags
}

resource "azurerm_storage_container" "metastore" {
  count                = var.create_metastore ? 1 : 0
  name                 = "unity-catalog"
  storage_account_id   = azurerm_storage_account.metastore[0].id
  container_access_type = "private"
}

resource "databricks_metastore" "main" {
  count         = var.create_metastore ? 1 : 0
  provider      = databricks.account
  name          = "metastore-${var.location}"
  region        = var.location
  storage_root  = "abfss://${azurerm_storage_container.metastore[0].name}@${azurerm_storage_account.metastore[0].name}.dfs.core.windows.net/"
  force_destroy = false
}

# ------------------------------------------------------------------------------
# Metastore Assignment to Workspace
# ------------------------------------------------------------------------------

resource "databricks_metastore_assignment" "shared" {
  provider     = databricks.account
  workspace_id = azurerm_databricks_workspace.shared.workspace_id
  metastore_id = var.create_metastore ? databricks_metastore.main[0].id : var.existing_metastore_id
}

# ------------------------------------------------------------------------------
# Per-Entity Catalogs
# Creates {entity}_{env} catalogs (e.g., qcc_prod, qcc_dev, cma_prod, cma_dev)
# Each catalog gets its own dedicated Azure Storage container for data isolation
# ------------------------------------------------------------------------------

locals {
  # Flatten entity x environment combinations
  entity_catalog_pairs = var.create_entity_catalogs ? flatten([
    for entity_key, entity in var.entities : [
      for env in var.catalog_environments : {
        key          = "${entity_key}_${env}"
        entity_key   = entity_key
        entity       = entity
        environment  = env
        catalog_name = "${entity_key}_${env}"
      }
    ]
  ]) : []

  entity_catalog_map = { for pair in local.entity_catalog_pairs : pair.key => pair }
}

# ------------------------------------------------------------------------------
# Per-Catalog Storage: dedicated storage account + container per catalog
# This ensures physical data isolation between entities and environments
# ------------------------------------------------------------------------------

resource "azurerm_storage_account" "catalog" {
  for_each = local.entity_catalog_map

  name                     = "st${var.project_name}${each.value.entity_key}${each.value.environment}"
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "GRS"
  is_hns_enabled           = true # Required for Unity Catalog (ADLS Gen2)

  tags = merge(local.workspace_tags, {
    Entity      = upper(each.value.entity_key)
    CostCenter  = each.value.entity.cost_center
    Environment = each.value.environment
    Purpose     = "unity-catalog-storage"
  })
}

resource "azurerm_storage_container" "catalog" {
  for_each = local.entity_catalog_map

  name                  = "catalog-data"
  storage_account_id    = azurerm_storage_account.catalog[each.key].id
  container_access_type = "private"
}

# Access Connector for Unity Catalog to access the storage accounts
resource "azurerm_databricks_access_connector" "catalog" {
  for_each = local.entity_catalog_map

  name                = "ac-${local.name_prefix}-${each.value.entity_key}-${each.value.environment}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  identity {
    type = "SystemAssigned"
  }

  tags = merge(local.workspace_tags, {
    Entity      = upper(each.value.entity_key)
    Environment = each.value.environment
  })
}

# Grant the access connector Storage Blob Data Contributor on each catalog's storage account
resource "azurerm_role_assignment" "catalog_storage" {
  for_each = local.entity_catalog_map

  scope                = azurerm_storage_account.catalog[each.key].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_databricks_access_connector.catalog[each.key].identity[0].principal_id
}

# Register storage credentials in Unity Catalog (one per entity-env)
resource "databricks_storage_credential" "catalog" {
  for_each = local.entity_catalog_map
  provider = databricks.workspace

  name = "cred-${each.value.entity_key}-${each.value.environment}"
  azure_managed_identity {
    access_connector_id = azurerm_databricks_access_connector.catalog[each.key].id
  }
  comment = "Storage credential for ${each.value.entity.full_name} ${each.value.environment} catalog"

  depends_on = [
    databricks_metastore_assignment.shared,
    azurerm_role_assignment.catalog_storage,
  ]
}

# Register external locations in Unity Catalog (one per catalog)
resource "databricks_external_location" "catalog" {
  for_each = local.entity_catalog_map
  provider = databricks.workspace

  name            = "loc-${each.value.entity_key}-${each.value.environment}"
  url             = "abfss://${azurerm_storage_container.catalog[each.key].name}@${azurerm_storage_account.catalog[each.key].name}.dfs.core.windows.net/"
  credential_name = databricks_storage_credential.catalog[each.key].name
  comment         = "Storage location for ${each.value.catalog_name} catalog"

  depends_on = [databricks_storage_credential.catalog]
}

# Create catalogs with dedicated storage root
resource "databricks_catalog" "entity" {
  for_each = local.entity_catalog_map
  provider = databricks.workspace
  name     = each.value.catalog_name
  comment  = "Catalog for ${each.value.entity.full_name} (${upper(each.value.entity_key)}) - ${each.value.environment} environment"

  storage_root = "abfss://${azurerm_storage_container.catalog[each.key].name}@${azurerm_storage_account.catalog[each.key].name}.dfs.core.windows.net/"

  properties = {
    entity           = upper(each.value.entity_key)
    cost_center      = each.value.entity.cost_center
    environment      = each.value.environment
    managed_by       = each.value.entity.managed_by
    classification   = each.value.entity.data_classification
  }

  depends_on = [
    databricks_metastore_assignment.shared,
    databricks_external_location.catalog,
  ]
}

# ------------------------------------------------------------------------------
# Default Schemas per Catalog (raw, curated, analytics, sandbox)
# ------------------------------------------------------------------------------

locals {
  default_schemas = ["raw", "curated", "analytics", "sandbox"]

  catalog_schema_pairs = flatten([
    for catalog_key, catalog_config in local.entity_catalog_map : [
      for schema in local.default_schemas : {
        key          = "${catalog_key}_${schema}"
        catalog_key  = catalog_key
        catalog_name = catalog_config.catalog_name
        schema_name  = schema
        entity       = catalog_config.entity
      }
    ]
  ])

  catalog_schema_map = { for pair in local.catalog_schema_pairs : pair.key => pair }
}

resource "databricks_schema" "entity" {
  for_each     = local.catalog_schema_map
  provider     = databricks.workspace
  catalog_name = databricks_catalog.entity[each.value.catalog_key].name
  name         = each.value.schema_name
  comment      = "${title(each.value.schema_name)} schema for ${each.value.entity.full_name}"
}
