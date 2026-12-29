# Application VM: no public IP, SSH only through Bastion, secrets through its managed identity.
# The identity and its single role (Key Vault Secrets User) come from scripts/bootstrap-azure.sh,
# because the pipeline must not be able to assign roles (ADR 0002, ADR 0006).

data "azurerm_user_assigned_identity" "app" {
  name                = "id-app-01"
  resource_group_name = data.azurerm_resource_group.app.name
}

resource "azurerm_network_interface" "app" {
  count               = var.deploy_app_vm ? 1 : 0
  name                = "nic-vm-app-01"
  location            = data.azurerm_resource_group.app.location
  resource_group_name = data.azurerm_resource_group.app.name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.workload.id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_linux_virtual_machine" "app" {
  #checkov:skip=CKV_AZURE_50:Extensions stay allowed: Defender for Servers and Azure Monitor Agent are delivered as VM extensions. Only the apply identity and PIM-activated admins can add one.
  count                 = var.deploy_app_vm ? 1 : 0
  name                  = "vm-app-01"
  location              = data.azurerm_resource_group.app.location
  resource_group_name   = data.azurerm_resource_group.app.name
  size                  = var.vm_size
  admin_username        = "azureuser"
  network_interface_ids = [azurerm_network_interface.app[0].id]
  secure_boot_enabled   = true
  vtpm_enabled          = true
  patch_mode            = "AutomaticByPlatform"
  patch_assessment_mode = "AutomaticByPlatform"
  tags                  = var.tags

  # Without egress the first boot cannot reach the package repositories
  depends_on = [
    azurerm_nat_gateway_public_ip_association.spoke,
    azurerm_subnet_nat_gateway_association.workload,
    azurerm_subnet_network_security_group_association.workload,
  ]

  admin_ssh_key {
    username   = "azureuser"
    public_key = trimspace(var.vm_admin_ssh_public_key)
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [data.azurerm_user_assigned_identity.app.id]
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  lifecycle {
    precondition {
      condition     = can(regex("^ssh-ed25519 [A-Za-z0-9+/=]+", var.vm_admin_ssh_public_key))
      error_message = "deploy_app_vm needs the VM_SSH_PUBLIC_KEY secret: a plain ssh-ed25519 public key."
    }
  }
}

resource "azurerm_dev_test_global_vm_shutdown_schedule" "app" {
  count                 = var.deploy_app_vm ? 1 : 0
  virtual_machine_id    = azurerm_linux_virtual_machine.app[0].id
  location              = data.azurerm_resource_group.app.location
  enabled               = true
  daily_recurrence_time = "0100"
  timezone              = "Central European Standard Time"

  notification_settings {
    enabled = false
  }
}
