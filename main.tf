# ==============================================================================
# DGE DIAB 2.0 - Shared Workspace for Small Entities
# Main Infrastructure: Resource Group, VNet, NSG, Workspace
# ==============================================================================

locals {
  # Resource naming
  name_prefix = "${var.project_name}-${var.environment}"

  # VNet CIDR calculation
  vnet_cidr = var.vnet_address_space == "/16" ? "${var.vnet_cidr_prefix}.0.0/16" : "${var.vnet_cidr_prefix}.0/24"

  # Subnet CIDRs depend on VNet size
  # /16 VNet: public /18, private /18 (16k IPs each - room for many clusters)
  # /24 VNet: public /26, private /26 (64 IPs each - ~10 clusters max)
  public_subnet_cidr = var.vnet_address_space == "/16" ? "${var.vnet_cidr_prefix}.0.0/18" : "${var.vnet_cidr_prefix}.0/26"
  private_subnet_cidr = var.vnet_address_space == "/16" ? "${var.vnet_cidr_prefix}.64.0/18" : "${var.vnet_cidr_prefix}.64/26"
  private_link_subnet_cidr = var.vnet_address_space == "/16" ? "${var.vnet_cidr_prefix}.128.0/24" : "${var.vnet_cidr_prefix}.128/28"

  # Managed resource group name
  managed_rg_name = var.databricks_managed_rg_name != "" ? var.databricks_managed_rg_name : "rg-${local.name_prefix}-managed"

  # Tags applied to the workspace and all Azure resources
  workspace_tags = merge(var.global_tags, {
    Entity      = "DGE-Shared"
    CostCenter  = "CC-DGE-SHARED"
    Environment = var.environment
    ManagedBy   = "DGE-IT"
  })
}

# ------------------------------------------------------------------------------
# Resource Group
# ------------------------------------------------------------------------------

resource "azurerm_resource_group" "main" {
  name     = "rg-${local.name_prefix}-shared"
  location = var.location
  tags     = local.workspace_tags
}

# ------------------------------------------------------------------------------
# Virtual Network
# ------------------------------------------------------------------------------

resource "azurerm_virtual_network" "main" {
  name                = "vnet-${local.name_prefix}-shared"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = [local.vnet_cidr]
  tags                = local.workspace_tags
}

# ------------------------------------------------------------------------------
# Network Security Group (Databricks-managed or custom)
# ------------------------------------------------------------------------------

resource "azurerm_network_security_group" "databricks" {
  name                = "nsg-${local.name_prefix}-databricks"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.workspace_tags
}

# ------------------------------------------------------------------------------
# Subnets
# ------------------------------------------------------------------------------

resource "azurerm_subnet" "public" {
  name                 = "snet-${local.name_prefix}-public"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = [local.public_subnet_cidr]

  delegation {
    name = "databricks-delegation"
    service_delegation {
      name = "Microsoft.Databricks/workspaces"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action",
        "Microsoft.Network/virtualNetworks/subnets/prepareNetworkPolicies/action",
        "Microsoft.Network/virtualNetworks/subnets/unprepareNetworkPolicies/action",
      ]
    }
  }
}

resource "azurerm_subnet" "private" {
  name                 = "snet-${local.name_prefix}-private"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = [local.private_subnet_cidr]

  delegation {
    name = "databricks-delegation"
    service_delegation {
      name = "Microsoft.Databricks/workspaces"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action",
        "Microsoft.Network/virtualNetworks/subnets/prepareNetworkPolicies/action",
        "Microsoft.Network/virtualNetworks/subnets/unprepareNetworkPolicies/action",
      ]
    }
  }
}

# Private Link subnet (no delegation, for private endpoints)
resource "azurerm_subnet" "private_link" {
  count                = var.enable_private_link ? 1 : 0
  name                 = "snet-${local.name_prefix}-privatelink"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = [local.private_link_subnet_cidr]
}

# ------------------------------------------------------------------------------
# NSG Associations
# ------------------------------------------------------------------------------

resource "azurerm_subnet_network_security_group_association" "public" {
  subnet_id                 = azurerm_subnet.public.id
  network_security_group_id = azurerm_network_security_group.databricks.id
}

resource "azurerm_subnet_network_security_group_association" "private" {
  subnet_id                 = azurerm_subnet.private.id
  network_security_group_id = azurerm_network_security_group.databricks.id
}

# ------------------------------------------------------------------------------
# NAT Gateway (optional - for stable egress IPs)
# ------------------------------------------------------------------------------

resource "azurerm_public_ip" "nat" {
  count               = var.enable_nat_gateway ? 1 : 0
  name                = "pip-${local.name_prefix}-nat"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.workspace_tags
}

resource "azurerm_nat_gateway" "main" {
  count               = var.enable_nat_gateway ? 1 : 0
  name                = "natgw-${local.name_prefix}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku_name            = "Standard"
  tags                = local.workspace_tags
}

resource "azurerm_nat_gateway_public_ip_association" "main" {
  count                = var.enable_nat_gateway ? 1 : 0
  nat_gateway_id       = azurerm_nat_gateway.main[0].id
  public_ip_address_id = azurerm_public_ip.nat[0].id
}

resource "azurerm_subnet_nat_gateway_association" "public" {
  count          = var.enable_nat_gateway ? 1 : 0
  subnet_id      = azurerm_subnet.public.id
  nat_gateway_id = azurerm_nat_gateway.main[0].id
}

resource "azurerm_subnet_nat_gateway_association" "private" {
  count          = var.enable_nat_gateway ? 1 : 0
  subnet_id      = azurerm_subnet.private.id
  nat_gateway_id = azurerm_nat_gateway.main[0].id
}

# ------------------------------------------------------------------------------
# Databricks Workspace
# ------------------------------------------------------------------------------

resource "azurerm_databricks_workspace" "shared" {
  name                        = "dbw-${local.name_prefix}-shared"
  location                    = azurerm_resource_group.main.location
  resource_group_name         = azurerm_resource_group.main.name
  sku                         = var.databricks_sku
  managed_resource_group_name = local.managed_rg_name
  tags                        = local.workspace_tags

  custom_parameters {
    virtual_network_id                                   = azurerm_virtual_network.main.id
    public_subnet_name                                   = azurerm_subnet.public.name
    private_subnet_name                                  = azurerm_subnet.private.name
    public_subnet_network_security_group_association_id   = azurerm_subnet_network_security_group_association.public.id
    private_subnet_network_security_group_association_id  = azurerm_subnet_network_security_group_association.private.id
    no_public_ip                                         = var.enable_no_public_ip
  }

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [
    azurerm_subnet_network_security_group_association.public,
    azurerm_subnet_network_security_group_association.private,
  ]
}
