# Example: an app spoke in an existing Azure Landing Zone.
# The VNet/subnet live in your spoke, the Private DNS zone in the connectivity
# subscription. Nothing here creates networking or DNS of its own.

terraform {
  required_version = ">= 1.7.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}
  storage_use_azuread = true
}

variable "private_endpoint_subnet_id" {
  type = string
}

variable "openai_private_dns_zone_id" {
  description = "privatelink.openai.azure.com in your connectivity subscription."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Your landing zone's central Log Analytics workspace, for the Q10 audit logs."
  type        = string
}

resource "azurerm_resource_group" "llm" {
  name     = "rg-llm-prod-swc"
  location = "swedencentral"
}

resource "azurerm_user_assigned_identity" "app" {
  name                = "id-llm-app-prod"
  location            = azurerm_resource_group.llm.location
  resource_group_name = azurerm_resource_group.llm.name
}

module "openai" {
  source = "../.."

  name                       = "aoai-llm-prod-swc"
  resource_group_name        = azurerm_resource_group.llm.name
  location                   = azurerm_resource_group.llm.location
  private_endpoint_subnet_id = var.private_endpoint_subnet_id
  private_dns_zone_ids       = [var.openai_private_dns_zone_id]
  log_analytics_workspace_id = var.log_analytics_workspace_id

  deployments = {
    chat = {
      # Check availability and retirement dates for your region before deploying:
      # https://learn.microsoft.com/azure/foundry/openai/concepts/model-retirement-schedule
      model_name    = "gpt-5.1"
      model_version = "2025-11-13"
      sku_name      = "DataZoneStandard"
      capacity      = 30
    }
  }

  inference_principal_ids = {
    app = azurerm_user_assigned_identity.app.principal_id
  }
}

output "openai_endpoint" {
  value = module.openai.endpoint
}
