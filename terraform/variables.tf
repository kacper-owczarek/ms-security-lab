variable "resource_group_name" {
  type    = string
  default = "rg-mslab"
}

variable "name_suffix" {
  description = "Short random suffix for globally unique names, e.g. k7q2"
  type        = string
}

variable "budget_email" {
  type      = string
  sensitive = true
}

variable "deploy_test_vm" {
  type    = bool
  default = false
}

variable "enable_sentinel" {
  description = "Onboard Microsoft Sentinel on law-mslab; starts the 31-day free period"
  type        = bool
  default     = false
}

variable "vm_admin_ssh_public_key" {
  description = "Plain ed25519 public key; Azure does not accept -sk keys here"
  type        = string
  default     = ""
}

variable "tags" {
  type = map(string)
  default = {
    project    = "ms-security-lab"
    env        = "lab"
    managed_by = "terraform"
  }
}