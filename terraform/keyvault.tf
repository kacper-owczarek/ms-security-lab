resource "azurerm_key_vault" "lab" {
  name                          = "kv-mslab-${var.name_suffix}"
  location                      = data.azurerm_resource_group.lab.location
  resource_group_name           = data.azurerm_resource_group.lab.name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  purge_protection_enabled      = true
  soft_delete_retention_days    = 7
  public_network_access_enabled = false
  tags                          = var.tags

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }
}

# The only network path to the vault: a private address in the spoke
resource "azurerm_private_dns_zone" "vault" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = data.azurerm_resource_group.net.name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "vault_spoke" {
  name                = "link-spoke"
  private_dns_zone_id = azurerm_private_dns_zone.vault.id
  virtual_network_id  = azurerm_virtual_network.spoke.id
  tags                = var.tags
}

resource "azurerm_private_endpoint" "vault" {
  name                = "pe-kv-mslab"
  location            = data.azurerm_resource_group.net.location
  resource_group_name = data.azurerm_resource_group.net.name
  subnet_id           = azurerm_subnet.endpoints.id
  tags                = var.tags

  depends_on = [azurerm_subnet_network_security_group_association.endpoints]

  private_service_connection {
    name                           = "kv-mslab"
    private_connection_resource_id = azurerm_key_vault.lab.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.vault.id]
  }
}

# Who reads which secret: AZKVAuditLogs in Sentinel
resource "azurerm_monitor_diagnostic_setting" "vault" {
  name                           = "to-law-mslab"
  target_resource_id             = azurerm_key_vault.lab.id
  log_analytics_workspace_id     = azurerm_log_analytics_workspace.sentinel.id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category_group = "audit"
  }
}
