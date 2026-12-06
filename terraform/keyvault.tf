resource "azurerm_key_vault" "lab" {
  #checkov:skip=CKV2_AZURE_32:Public network access is disabled and nothing in the lab VNet reads secrets yet; a private endpoint adds cost without risk reduction here. Revisit if a workload in the VNet needs the vault.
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