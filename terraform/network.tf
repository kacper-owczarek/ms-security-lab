# Hub and spoke without public IPs on workloads (ADR 0006).
# The hub holds Azure Firewall when it is deployed; its subnet comes with the firewall code.

resource "azurerm_virtual_network" "hub" {
  name                = "vnet-mslab-hub"
  location            = data.azurerm_resource_group.net.location
  resource_group_name = data.azurerm_resource_group.net.name
  address_space       = ["10.40.0.0/24"]
  tags                = var.tags
}

resource "azurerm_virtual_network" "spoke" {
  name                = "vnet-mslab-spoke"
  location            = data.azurerm_resource_group.net.location
  resource_group_name = data.azurerm_resource_group.net.name
  address_space       = ["10.50.0.0/16"]
  tags                = var.tags
}

resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  name                      = "peer-hub-to-spoke"
  resource_group_name       = data.azurerm_resource_group.net.name
  virtual_network_name      = azurerm_virtual_network.hub.name
  remote_virtual_network_id = azurerm_virtual_network.spoke.id
}

resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  name                      = "peer-spoke-to-hub"
  resource_group_name       = data.azurerm_resource_group.net.name
  virtual_network_name      = azurerm_virtual_network.spoke.name
  remote_virtual_network_id = azurerm_virtual_network.hub.id
  allow_forwarded_traffic   = true # return traffic from the firewall in the hub
}

# Workload subnet: private, so egress exists only through the NAT gateway below
resource "azurerm_subnet" "workload" {
  name                            = "snet-workload"
  resource_group_name             = data.azurerm_resource_group.net.name
  virtual_network_name            = azurerm_virtual_network.spoke.name
  address_prefixes                = ["10.50.1.0/24"]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "workload" {
  name                = "nsg-workload"
  location            = data.azurerm_resource_group.net.location
  resource_group_name = data.azurerm_resource_group.net.name
  tags                = var.tags

  security_rule {
    name                       = "allow-ssh-from-bastion-developer"
    description                = "Bastion Developer connects from the Azure platform address, not from a subnet"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "168.63.129.16/32"
    destination_address_prefix = "10.50.1.0/24"
  }

  # Overrides the default rule that lets the whole virtual network and its peers in
  security_rule {
    name                       = "deny-all-inbound"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "workload" {
  subnet_id                 = azurerm_subnet.workload.id
  network_security_group_id = azurerm_network_security_group.workload.id
}

# Private endpoints: reachable only from the workload subnet over HTTPS
resource "azurerm_subnet" "endpoints" {
  name                              = "snet-endpoints"
  resource_group_name               = data.azurerm_resource_group.net.name
  virtual_network_name              = azurerm_virtual_network.spoke.name
  address_prefixes                  = ["10.50.2.0/24"]
  default_outbound_access_enabled   = false
  private_endpoint_network_policies = "NetworkSecurityGroupEnabled" # without this the NSG does not apply to private endpoints
}

resource "azurerm_network_security_group" "endpoints" {
  name                = "nsg-endpoints"
  location            = data.azurerm_resource_group.net.location
  resource_group_name = data.azurerm_resource_group.net.name
  tags                = var.tags

  security_rule {
    name                       = "allow-https-from-workload"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "10.50.1.0/24"
    destination_address_prefix = "10.50.2.0/24"
  }

  security_rule {
    name                       = "deny-all-inbound"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "endpoints" {
  subnet_id                 = azurerm_subnet.endpoints.id
  network_security_group_id = azurerm_network_security_group.endpoints.id
}

# Outbound internet for the VM; billed per hour, so it exists only together with the VM
resource "azurerm_public_ip" "nat" {
  count               = var.deploy_app_vm ? 1 : 0
  name                = "pip-nat-mslab"
  location            = data.azurerm_resource_group.net.location
  resource_group_name = data.azurerm_resource_group.net.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway" "spoke" {
  count               = var.deploy_app_vm ? 1 : 0
  name                = "ng-mslab"
  location            = data.azurerm_resource_group.net.location
  resource_group_name = data.azurerm_resource_group.net.name
  sku_name            = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway_public_ip_association" "spoke" {
  count                = var.deploy_app_vm ? 1 : 0
  nat_gateway_id       = azurerm_nat_gateway.spoke[0].id
  public_ip_address_id = azurerm_public_ip.nat[0].id
}

resource "azurerm_subnet_nat_gateway_association" "workload" {
  count          = var.deploy_app_vm ? 1 : 0
  subnet_id      = azurerm_subnet.workload.id
  nat_gateway_id = azurerm_nat_gateway.spoke[0].id
}

# Developer tier: free, one session at a time, no peering, so it sits in the spoke
resource "azurerm_bastion_host" "spoke" {
  name                = "bas-mslab"
  location            = data.azurerm_resource_group.net.location
  resource_group_name = data.azurerm_resource_group.net.name
  sku                 = "Developer"
  virtual_network_id  = azurerm_virtual_network.spoke.id
  tags                = var.tags
}
