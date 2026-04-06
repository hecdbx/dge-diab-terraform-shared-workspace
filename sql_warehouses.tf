# ==============================================================================
# SQL Warehouses - Per-entity with tags for cost attribution
# ==============================================================================

resource "databricks_sql_endpoint" "entity" {
  for_each = { for k, v in var.entities : k => v if v.create_sql_warehouse }
  provider = databricks.workspace

  name             = "${upper(each.key)} SQL Warehouse"
  cluster_size     = each.value.sql_warehouse_size
  min_num_clusters = 1
  max_num_clusters = 1
  auto_stop_mins   = 15

  warehouse_type       = "PRO"
  enable_photon        = true
  spot_instance_policy = "COST_OPTIMIZED"

  tags {
    custom_tags {
      key   = "Entity"
      value = upper(each.key)
    }
    custom_tags {
      key   = "CostCenter"
      value = each.value.cost_center
    }
    custom_tags {
      key   = "Environment"
      value = var.environment
    }
    custom_tags {
      key   = "WorkloadType"
      value = "SQL-Analytics"
    }
    custom_tags {
      key   = "ManagedBy"
      value = each.value.managed_by
    }
  }

  depends_on = [databricks_metastore_assignment.shared]
}
