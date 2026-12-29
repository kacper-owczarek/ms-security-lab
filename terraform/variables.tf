variable "resource_group_name" {
  description = "Log Analytics, Sentinel and Key Vault"
  type        = string
  default     = "rg-mslab"
}

variable "network_resource_group_name" {
  description = "Hub, spoke, NAT gateway, Bastion and private endpoints"
  type        = string
  default     = "rg-mslab-net"
}

variable "app_resource_group_name" {
  description = "Application VM and its managed identity"
  type        = string
  default     = "rg-mslab-app"
}

variable "name_suffix" {
  description = "Short random suffix for globally unique names, e.g. k7q2"
  type        = string
}

variable "budget_email" {
  description = "Recipient of budget alerts"
  type        = string
  sensitive   = true
}

variable "deploy_app_vm" {
  description = "Deploy the application VM and the NAT gateway it needs; both are billed per hour"
  type        = bool
  default     = true
}

variable "vm_size" {
  description = "2 vCPU and 4 GiB: Defender for Endpoint and Azure Monitor Agent do not fit safely in the 1 GiB of B2ats_v2"
  type        = string
  default     = "Standard_B2als_v2"
}

variable "enable_sentinel" {
  description = "Onboard Microsoft Sentinel on law-mslab; starts the 31-day free period"
  type        = bool
  default     = true
}

variable "vm_admin_ssh_public_key" {
  description = "Plain ed25519 public key; Azure does not accept -sk keys here. May be empty when deploy_app_vm is false"
  type        = string
}

variable "tags" {
  description = "Tags on every resource"
  type        = map(string)
  default = {
    project    = "ms-security-lab"
    env        = "lab"
    managed_by = "terraform"
  }
}
