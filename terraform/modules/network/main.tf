# Network: VNet, app & database subnets, NSGs, private DNS for PostgreSQL, Bastion Developer
# Inbound from internet: 443 ONLY. NO public SSH

locals {
  app_cidr      = cidrsubnet(var.address_space, 8, 1)
  database_cidr = cidrsubnet(var.address_space, 8, 2)
}

resource "azurerm_virtual_network" "main" {
  name                = "vnet-${var.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = [var.address_space]
  tags                = var.tags
}

resource "azurerm_subnet" "app" {
  name                            = "snet-app"
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.main.name
  address_prefixes                = [local.app_cidr]
  default_outbound_access_enabled = false # Outbound via VM public IP ONLY

  # Key Vault firewall trusts this subnet - NO private endpoint (~$7/month)
  service_endpoint {
    service = "Microsoft.KeyVault"
  }
}

resource "azurerm_subnet" "database" {
  name                            = "snet-database"
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.main.name
  address_prefixes                = [local.database_cidr]
  default_outbound_access_enabled = false

  delegation {
    name = "postgresql"
    service_delegation {
      name    = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_network_security_group" "app" {
  name                = "nsg-${var.name}-app"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_network_security_rule" "app_https" {
  name                        = "allow-https"
  network_security_group_name = azurerm_network_security_group.app.name
  resource_group_name         = var.resource_group_name
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_address_prefix       = "Internet"
  source_port_range           = "*"
  destination_address_prefix  = local.app_cidr
  destination_port_range      = "443"
}

# Bastion Developer connects from Azure platform IP, NOT internet
resource "azurerm_network_security_rule" "app_bastion" {
  count = var.bastion_enabled ? 1 : 0

  name                        = "allow-bastion-ssh"
  network_security_group_name = azurerm_network_security_group.app.name
  resource_group_name         = var.resource_group_name
  priority                    = 110
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_address_prefix       = "168.63.129.16"
  source_port_range           = "*"
  destination_address_prefix  = local.app_cidr
  destination_port_range      = "22"
}

# Explicit - default rules allow ALL VNet traffic
resource "azurerm_network_security_rule" "app_deny" {
  name                        = "deny-all-inbound"
  network_security_group_name = azurerm_network_security_group.app.name
  resource_group_name         = var.resource_group_name
  priority                    = 4096
  direction                   = "Inbound"
  access                      = "Deny"
  protocol                    = "*"
  source_address_prefix       = "*"
  source_port_range           = "*"
  destination_address_prefix  = "*"
  destination_port_range      = "*"
}

resource "azurerm_network_security_group" "database" {
  name                = "nsg-${var.name}-database"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_network_security_rule" "database_postgres" {
  name                        = "allow-postgres-from-app"
  network_security_group_name = azurerm_network_security_group.database.name
  resource_group_name         = var.resource_group_name
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_address_prefix       = local.app_cidr
  source_port_range           = "*"
  destination_address_prefix  = local.database_cidr
  destination_port_range      = "5432"
}

resource "azurerm_network_security_rule" "database_deny" {
  name                        = "deny-all-inbound"
  network_security_group_name = azurerm_network_security_group.database.name
  resource_group_name         = var.resource_group_name
  priority                    = 4096
  direction                   = "Inbound"
  access                      = "Deny"
  protocol                    = "*"
  source_address_prefix       = "*"
  source_port_range           = "*"
  destination_address_prefix  = "*"
  destination_port_range      = "*"
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

resource "azurerm_subnet_network_security_group_association" "database" {
  subnet_id                 = azurerm_subnet.database.id
  network_security_group_id = azurerm_network_security_group.database.id
}

# PostgreSQL private access: name resolves ONLY inside VNet
resource "azurerm_private_dns_zone" "postgres" {
  name                = "${var.name}.private.postgres.database.azure.com"
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "postgres" {
  name                = "vnet-${var.name}"
  private_dns_zone_id = azurerm_private_dns_zone.postgres.id
  virtual_network_id  = azurerm_virtual_network.main.id
  tags                = var.tags

  # VNet must be "Succeeded" - subnets & NSG associations update it
  depends_on = [
    azurerm_subnet_network_security_group_association.app,
    azurerm_subnet_network_security_group_association.database,
  ]
}

# Developer SKU: free, NO public IP, NO AzureBastionSubnet. Portal ONLY
resource "azurerm_bastion_host" "main" {
  count = var.bastion_enabled ? 1 : 0

  name                = "bas-${var.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "Developer"
  virtual_network_id  = azurerm_virtual_network.main.id
  tags                = var.tags

  # VNet must be "Succeeded" - subnets & NSG associations update it
  depends_on = [
    azurerm_subnet_network_security_group_association.app,
    azurerm_subnet_network_security_group_association.database,
  ]
}
