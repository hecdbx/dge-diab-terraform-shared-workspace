# ==============================================================================
# Cluster Policies - Per-entity compute guardrails
# Each entity gets policies for: Interactive, ETL/Jobs, and SQL
# ==============================================================================

# ------------------------------------------------------------------------------
# Per-Entity Interactive (All-Purpose) Cluster Policy
# ------------------------------------------------------------------------------

resource "databricks_cluster_policy" "entity_interactive" {
  for_each = var.entities
  provider = databricks.workspace
  name     = "${upper(each.key)} - Interactive Clusters"

  definition = jsonencode({
    # --- Tags (FIXED - enforced, cannot be changed by user) ---
    "custom_tags.Entity" = {
      type  = "fixed"
      value = upper(each.key)
    }
    "custom_tags.CostCenter" = {
      type  = "fixed"
      value = each.value.cost_center
    }
    "custom_tags.Environment" = {
      type  = "fixed"
      value = var.environment
    }
    "custom_tags.ManagedBy" = {
      type  = "fixed"
      value = each.value.managed_by
    }
    "custom_tags.WorkloadType" = {
      type  = "fixed"
      value = "Interactive"
    }

    # --- Compute Limits ---
    "num_workers" = {
      type       = "range"
      minValue   = 0
      maxValue   = each.value.max_cluster_workers
      defaultValue = 1
    }
    "autoscale.min_workers" = {
      type       = "range"
      minValue   = 1
      maxValue   = 2
      defaultValue = 1
    }
    "autoscale.max_workers" = {
      type       = "range"
      minValue   = 1
      maxValue   = each.value.max_cluster_workers
      defaultValue = each.value.max_cluster_workers
    }

    # --- Auto-termination ---
    "autotermination_minutes" = {
      type       = "range"
      minValue   = 10
      maxValue   = each.value.auto_terminate_mins
      defaultValue = each.value.auto_terminate_mins
    }

    # --- Node Types ---
    "node_type_id" = {
      type = "allowlist"
      values = var.allowed_node_types
      defaultValue = var.allowed_node_types[0]
    }
    "driver_node_type_id" = {
      type = "allowlist"
      values = var.allowed_node_types
      defaultValue = var.allowed_node_types[0]
    }

    # --- Runtime ---
    "spark_version" = {
      type         = "regex"
      pattern      = "1[4-9]\\.[0-9]+\\.x-scala.*"
      defaultValue = var.default_dbr_version
    }
    "runtime_engine" = var.enforce_photon ? {
      type  = "fixed"
      value = "PHOTON"
    } : {}

    # --- Data Access Mode ---
    "data_security_mode" = {
      type  = "fixed"
      value = var.data_access_mode
    }

    # --- Spot Instances ---
    "azure_attributes.first_on_demand" = {
      type         = "fixed"
      value        = 1
      hidden       = true
    }
    "azure_attributes.spot_bid_max_price" = {
      type         = "fixed"
      value        = -1
      hidden       = true
    }

    # --- Logging ---
    "cluster_log_conf.type" = {
      type  = "fixed"
      value = "DBFS"
    }
  })

  depends_on = [databricks_metastore_assignment.shared]
}

# ------------------------------------------------------------------------------
# Per-Entity Jobs Cluster Policy (tighter limits, spot-heavy)
# ------------------------------------------------------------------------------

resource "databricks_cluster_policy" "entity_jobs" {
  for_each = var.entities
  provider = databricks.workspace
  name     = "${upper(each.key)} - Job Clusters"

  definition = jsonencode({
    # --- Tags ---
    "custom_tags.Entity" = {
      type  = "fixed"
      value = upper(each.key)
    }
    "custom_tags.CostCenter" = {
      type  = "fixed"
      value = each.value.cost_center
    }
    "custom_tags.Environment" = {
      type  = "fixed"
      value = var.environment
    }
    "custom_tags.ManagedBy" = {
      type  = "fixed"
      value = each.value.managed_by
    }
    "custom_tags.WorkloadType" = {
      type  = "fixed"
      value = "ETL"
    }

    # --- Compute Limits (higher for jobs) ---
    "autoscale.min_workers" = {
      type         = "range"
      minValue     = 1
      maxValue     = 4
      defaultValue = 2
    }
    "autoscale.max_workers" = {
      type       = "range"
      minValue   = 1
      maxValue   = each.value.max_cluster_workers * 2
      defaultValue = each.value.max_cluster_workers
    }

    # --- Auto-termination (shorter for jobs) ---
    "autotermination_minutes" = {
      type  = "fixed"
      value = 10
    }

    # --- Node Types ---
    "node_type_id" = {
      type = "allowlist"
      values = var.allowed_node_types
      defaultValue = var.allowed_node_types[0]
    }

    # --- Runtime ---
    "spark_version" = {
      type         = "regex"
      pattern      = "1[4-9]\\.[0-9]+\\.x-scala.*"
      defaultValue = var.default_dbr_version
    }
    "runtime_engine" = var.enforce_photon ? {
      type  = "fixed"
      value = "PHOTON"
    } : {}

    # --- Data Access Mode ---
    "data_security_mode" = {
      type  = "fixed"
      value = "SINGLE_USER"
    }

    # --- Spot Instances (more aggressive for jobs) ---
    "azure_attributes.first_on_demand" = {
      type   = "fixed"
      value  = 1
      hidden = true
    }
    "azure_attributes.availability" = {
      type  = "fixed"
      value = "SPOT_WITH_FALLBACK_AZURE"
    }
  })

  depends_on = [databricks_metastore_assignment.shared]
}

# ------------------------------------------------------------------------------
# Shared Unrestricted Policy for Workspace Admins (DGE Central)
# ------------------------------------------------------------------------------

resource "databricks_cluster_policy" "admin" {
  provider = databricks.workspace
  name     = "DGE-ADMIN - Unrestricted (Admin Only)"

  definition = jsonencode({
    "custom_tags.Entity" = {
      type  = "fixed"
      value = "DGE-CENTRAL"
    }
    "custom_tags.CostCenter" = {
      type  = "fixed"
      value = "CC-DGE-ADMIN"
    }
    "custom_tags.Environment" = {
      type  = "fixed"
      value = var.environment
    }
    "custom_tags.WorkloadType" = {
      type  = "fixed"
      value = "Admin"
    }
    "autotermination_minutes" = {
      type       = "range"
      minValue   = 10
      maxValue   = 120
      defaultValue = 30
    }
  })

  depends_on = [databricks_metastore_assignment.shared]
}
