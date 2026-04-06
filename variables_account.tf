# ==============================================================================
# Account-level variables (separated for clarity)
# ==============================================================================

variable "databricks_account_id" {
  description = "Databricks account ID (found in Account Console > Settings)"
  type        = string
  sensitive   = true
}
