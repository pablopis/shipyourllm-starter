# Test fixture for tests/diagnostics.tftest.hcl: a greenfield deployment. Everything
# the module is wired to is created in the same plan, so its IDs are unknown until
# apply. The module must still plan; before diagnostics_enabled existed, this
# failed with "Invalid count argument".

resource "azurerm_log_analytics_workspace" "new" {
  name                = "log-greenfield"
  resource_group_name = "rg-llm"
  location            = "swedencentral"
}

resource "azurerm_user_assigned_identity" "app" {
  name                = "id-greenfield"
  resource_group_name = "rg-llm"
  location            = "swedencentral"
}

resource "azurerm_subnet" "pe" {
  name                 = "snet-pe"
  resource_group_name  = "rg-net"
  virtual_network_name = "vnet-spoke"
  address_prefixes     = ["10.0.1.0/24"]
}

resource "azurerm_private_dns_zone" "this" {
  name                = "privatelink.openai.azure.com"
  resource_group_name = "rg-dns"
}

module "under_test" {
  source = "../.."

  name                       = "aoai-greenfield"
  resource_group_name        = "rg-llm"
  location                   = "swedencentral"
  private_endpoint_subnet_id = azurerm_subnet.pe.id
  private_dns_zone_ids       = [azurerm_private_dns_zone.this.id]
  deployments = {
    chat = { model_name = "gpt-5.1", model_version = "2025-11-13" }
  }
  inference_principal_ids    = { app = azurerm_user_assigned_identity.app.principal_id }
  log_analytics_workspace_id = azurerm_log_analytics_workspace.new.id
}
