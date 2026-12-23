locals {
  dns_zone_group_name = "default"
}

# Azure OpenAI with keys disabled and no public network path.
resource "azurerm_cognitive_account" "this" {
  name                          = var.name
  location                      = var.location
  resource_group_name           = var.resource_group_name
  kind                          = var.kind
  sku_name                      = "S0"
  custom_subdomain_name         = var.name # required for Entra ID auth and private endpoints
  local_auth_enabled            = false    # Q01: API keys disabled
  public_network_access_enabled = false    # Q06: no public endpoint
  tags                          = var.tags

  identity {
    type = "SystemAssigned"
  }

  network_acls {
    default_action = "Deny"
  }
}

resource "azurerm_cognitive_deployment" "this" {
  for_each = var.deployments

  name                   = each.key
  cognitive_account_id   = azurerm_cognitive_account.this.id
  version_upgrade_option = each.value.version_upgrade_option
  rai_policy_name        = each.value.rai_policy_name

  model {
    format  = "OpenAI"
    name    = each.value.model_name
    version = each.value.model_version # pinned; retirements surface as a failed plan, not a silent swap
  }

  sku {
    name     = each.value.sku_name # Q11: EU processing boundary
    capacity = each.value.capacity
  }
}

# Private endpoint into your spoke. Two variants so a policy-managed DNS zone
# group (ALZ DeployIfNotExists) doesn't show up as drift on every plan.
resource "azurerm_private_endpoint" "this" {
  count = var.dns_zone_group_managed_by_policy ? 0 : 1

  name                = "pe-${var.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-${var.name}"
    private_connection_resource_id = azurerm_cognitive_account.this.id
    subresource_names              = ["account"]
    is_manual_connection           = false
  }

  dynamic "private_dns_zone_group" {
    for_each = length(var.private_dns_zone_ids) > 0 ? [1] : []
    content {
      name                 = local.dns_zone_group_name
      private_dns_zone_ids = var.private_dns_zone_ids
    }
  }
}

resource "azurerm_private_endpoint" "policy_managed_dns" {
  count = var.dns_zone_group_managed_by_policy ? 1 : 0

  name                = "pe-${var.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-${var.name}"
    private_connection_resource_id = azurerm_cognitive_account.this.id
    subresource_names              = ["account"]
    is_manual_connection           = false
  }

  lifecycle {
    ignore_changes = [private_dns_zone_group]
  }
}

# Q02: inference-only role for app identities, scoped to this account.
resource "azurerm_role_assignment" "inference" {
  for_each = var.inference_principal_ids

  scope                = azurerm_cognitive_account.this.id
  role_definition_name = "Cognitive Services OpenAI User"
  principal_id         = each.value
}

resource "azurerm_monitor_diagnostic_setting" "this" {
  count = var.diagnostics_enabled ? 1 : 0

  name                       = "diag-${var.name}"
  target_resource_id         = azurerm_cognitive_account.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "audit"
  }

  enabled_log {
    category_group = "allLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }

  lifecycle {
    precondition {
      condition     = var.log_analytics_workspace_id != null
      error_message = "Q10: diagnostics_enabled is true but log_analytics_workspace_id isn't set. Pass the workspace ID, or set diagnostics_enabled = false and record the missing audit logs as a Q10 exception."
    }
  }
}
