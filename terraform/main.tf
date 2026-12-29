data "azurerm_client_config" "current" {}

# Resource groups come from scripts/bootstrap-azure.sh. The Tier 0 group is deliberately absent:
# the pipeline has no access to it (ADR 0006).
data "azurerm_resource_group" "lab" {
  name = var.resource_group_name
}

data "azurerm_resource_group" "net" {
  name = var.network_resource_group_name
}

data "azurerm_resource_group" "app" {
  name = var.app_resource_group_name
}

resource "azurerm_log_analytics_workspace" "sentinel" {
  name                = "law-mslab"
  location            = data.azurerm_resource_group.lab.location
  resource_group_name = data.azurerm_resource_group.lab.name
  sku                 = "PerGB2018"
  retention_in_days   = 90 # included with Sentinel at no extra cost
  daily_quota_gb      = 1  # hard cost fuse for the lab
  tags                = var.tags

  local_authentication_enabled = false # Entra ID only, no shared workspace keys
}

resource "azurerm_sentinel_log_analytics_workspace_onboarding" "this" {
  count        = var.enable_sentinel ? 1 : 0
  workspace_id = azurerm_log_analytics_workspace.sentinel.id
}

resource "azurerm_consumption_budget_resource_group" "lab" {
  name              = "budget-mslab"
  resource_group_id = data.azurerm_resource_group.lab.id
  amount            = 50 # in the billing currency of the subscription
  time_grain        = "Monthly"

  time_period {
    start_date = "2026-12-01T00:00:00Z"
  }

  notification {
    enabled        = true
    threshold      = 50
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_emails = [var.budget_email]
  }

  notification {
    enabled        = true
    threshold      = 100
    operator       = "GreaterThan"
    threshold_type = "Forecasted"
    contact_emails = [var.budget_email]
  }
}
