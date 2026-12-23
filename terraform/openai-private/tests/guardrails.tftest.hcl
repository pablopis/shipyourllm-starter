# Plan-only tests against a mocked azurerm provider: no Azure credentials needed.
# They pin the security-review answers this module exists to guarantee.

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

run "keys_disabled_and_no_public_access" {
  command = plan

  assert {
    condition     = azurerm_cognitive_account.this.local_auth_enabled == false
    error_message = "Q01: API keys must be disabled."
  }
  assert {
    condition     = azurerm_cognitive_account.this.public_network_access_enabled == false
    error_message = "Q06: public network access must be disabled."
  }
  assert {
    condition     = azurerm_cognitive_account.this.network_acls[0].default_action == "Deny"
    error_message = "Q06: network ACL default must be Deny."
  }
}

run "eu_processing_and_pinned_model" {
  command = plan

  assert {
    condition     = azurerm_cognitive_deployment.this["chat"].sku[0].name == "DataZoneStandard"
    error_message = "Q11: default SKU must be DataZoneStandard."
  }
  assert {
    condition     = azurerm_cognitive_deployment.this["chat"].version_upgrade_option == "NoAutoUpgrade"
    error_message = "Model version must not auto-upgrade by default."
  }
}

run "byo_dns_zone_from_connectivity_subscription" {
  command = plan

  assert {
    condition     = length(azurerm_private_endpoint.this) == 1 && length(azurerm_private_endpoint.policy_managed_dns) == 0
    error_message = "Expected the Terraform-managed DNS zone group variant."
  }
  assert {
    condition     = azurerm_private_endpoint.this[0].private_dns_zone_group[0].private_dns_zone_ids == var.private_dns_zone_ids
    error_message = "Q07: the private endpoint must link the central DNS zone you pass in."
  }
}

run "alz_policy_managed_dns" {
  command = plan

  variables {
    private_dns_zone_ids             = []
    dns_zone_group_managed_by_policy = true
  }

  assert {
    condition     = length(azurerm_private_endpoint.policy_managed_dns) == 1 && length(azurerm_private_endpoint.this) == 0
    error_message = "Expected the policy-managed DNS variant."
  }
}

run "inference_role_is_least_privilege" {
  command = plan

  assert {
    condition     = azurerm_role_assignment.inference["app"].role_definition_name == "Cognitive Services OpenAI User"
    error_message = "Q02: app identities get the inference-only role, not Contributor."
  }
}

run "rejects_global_sku" {
  command = plan

  variables {
    deployments = {
      chat = { model_name = "gpt-5.1", model_version = "2025-11-13", sku_name = "GlobalStandard" }
    }
  }

  expect_failures = [var.deployments]
}

run "rejects_non_eu_region" {
  command = plan

  variables {
    location = "eastus"
  }

  expect_failures = [var.location]
}
