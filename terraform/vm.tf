resource "azurerm_network_interface" "testvm" {
  count               = var.deploy_test_vm ? 1 : 0
  name                = "nic-vm-test-01"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.workload.id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_linux_virtual_machine" "testvm" {
  count                 = var.deploy_test_vm ? 1 : 0
  name                  = "vm-test-01"
  location              = data.azurerm_resource_group.lab.location
  resource_group_name   = data.azurerm_resource_group.lab.name
  size                  = "Standard_B2ats_v2"
  admin_username        = "azureuser"
  network_interface_ids = [azurerm_network_interface.testvm[0].id]
  tags                  = var.tags

  admin_ssh_key {
    username   = "azureuser"
    public_key = var.vm_admin_ssh_public_key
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
}

resource "azurerm_dev_test_global_vm_shutdown_schedule" "testvm" {
  count                 = var.deploy_test_vm ? 1 : 0
  virtual_machine_id    = azurerm_linux_virtual_machine.testvm[0].id
  location              = data.azurerm_resource_group.lab.location
  enabled               = true
  daily_recurrence_time = "0100"
  timezone              = "Central European Standard Time"

  notification_settings {
    enabled = false
  }
}