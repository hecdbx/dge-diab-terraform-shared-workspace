# ==============================================================================
# Azure Policy - Enforce mandatory tags on all Databricks resources
# ==============================================================================

# ------------------------------------------------------------------------------
# Policy: Deny Databricks workspace creation without mandatory tags
# ------------------------------------------------------------------------------

resource "azurerm_resource_group_policy_assignment" "require_tags" {
  for_each             = var.enforce_tags_with_azure_policy ? toset(var.mandatory_tag_keys) : toset([])
  name                 = "require-tag-${lower(each.key)}"
  resource_group_id    = azurerm_resource_group.main.id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/726aca4c-86e9-4b04-b0c5-073027359532" # Built-in: Require a tag on resources

  parameters = jsonencode({
    tagName = {
      value = each.key
    }
  })

  non_compliance_message {
    content = "Resource must have the '${each.key}' tag. This is required for DGE entity cost attribution and governance."
  }
}

# ------------------------------------------------------------------------------
# Policy: Inherit tag from resource group if not set
# This ensures resources created inside the RG get tags even if not explicitly set
# ------------------------------------------------------------------------------

resource "azurerm_resource_group_policy_assignment" "inherit_entity_tag" {
  count                = var.enforce_tags_with_azure_policy ? 1 : 0
  name                 = "inherit-entity-tag"
  resource_group_id    = azurerm_resource_group.main.id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/ea3f2387-9b95-492a-a190-fcbef6417b21" # Built-in: Inherit a tag from the resource group

  parameters = jsonencode({
    tagName = {
      value = "Entity"
    }
  })

  location = var.location

  identity {
    type = "SystemAssigned"
  }
}
