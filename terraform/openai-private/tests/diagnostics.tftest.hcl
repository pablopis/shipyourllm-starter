# Diagnostic settings (Q10 audit logs): on by default, need a workspace, can be
# turned off on purpose, and must plan when the workspace is created in the same apply.

mock_provider "azurerm" {
  mock_resource "azurerm_cognitive_account" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-llm/providers/Microsoft.CognitiveServices/accounts/aoai-llm-prod-eu"
    }
  }
}

variables {
  name                       = "aoai-llm-prod-eu"
  resource_group_name        = "rg-llm"
  location                   = "swedencentral"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-net/providers/Microsoft.Network/virtualNetworks/vnet-spoke/subnets/snet-pe"
  private_dns_zone_ids       = ["/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-dns/providers/Microsoft.Network/privateDnsZones/privatelink.openai.azure.com"]
  deployments = {
    chat = { model_name = "gpt-5.1", model_version = "2025-11-13" }
  }
  inference_principal_ids    = { app = "22222222-2222-2222-2222-222222222222" }
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-mgmt/providers/Microsoft.OperationalInsights/workspaces/log-central"
}

run "diagnostics_go_to_the_workspace" {
  command = plan

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.this) == 1
    error_message = "Q10: diagnostics are on by default."
  }
  assert {
    condition     = azurerm_monitor_diagnostic_setting.this[0].log_analytics_workspace_id == var.log_analytics_workspace_id
    error_message = "Q10: audit logs must go to the workspace that was passed in."
  }
}

run "diagnostics_need_a_workspace" {
  command = plan

  variables {
    log_analytics_workspace_id = null
  }

  expect_failures = [azurerm_monitor_diagnostic_setting.this]
}

run "diagnostics_can_be_turned_off" {
  command = plan

  variables {
    diagnostics_enabled        = false
    log_analytics_workspace_id = null
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.this) == 0
    error_message = "diagnostics_enabled = false must create no diagnostic setting."
  }
}

run "plans_when_the_workspace_is_created_in_the_same_apply" {
  command = plan

  module {
    source = "./tests/greenfield"
  }
}
