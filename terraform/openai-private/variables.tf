variable "name" {
  description = "Name of the Azure OpenAI account. Also used as the custom subdomain, which Entra ID auth and private endpoints require."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,62}[a-z0-9]$", var.name))
    error_message = "Use 3-64 lowercase letters, digits or hyphens; it becomes <name>.openai.azure.com."
  }
}

variable "resource_group_name" {
  description = "Existing resource group in your spoke subscription."
  type        = string
}

variable "location" {
  description = "EU region for the account. Non-EU regions are rejected so residency is enforced at plan time."
  type        = string

  validation {
    condition = contains([
      "swedencentral", "westeurope", "northeurope", "francecentral", "germanywestcentral",
      "italynorth", "polandcentral", "spaincentral", "switzerlandnorth", "norwayeast"
    ], var.location)
    error_message = "location must be an EU/EEA region (switzerlandnorth and norwayeast are EEA/adequacy, review with your DPO). Model availability differs by region: check before choosing."
  }
}

variable "kind" {
  description = "OpenAI (Azure OpenAI) or AIServices (Foundry resource)."
  type        = string
  default     = "OpenAI"

  validation {
    condition     = contains(["OpenAI", "AIServices"], var.kind)
    error_message = "kind must be OpenAI or AIServices."
  }
}

variable "deployments" {
  description = <<-EOT
    Model deployments, keyed by deployment name. Pin model_version explicitly and
    keep version_upgrade_option = "NoAutoUpgrade" so a retirement fails in your
    pipeline instead of silently changing behaviour in production.
    sku_name: DataZoneStandard (processing stays in the EU data zone) or Standard
    (processing in the resource's region). Global* SKUs are rejected because they
    may process prompts outside the EU.
  EOT
  type = map(object({
    model_name             = string
    model_version          = string
    sku_name               = optional(string, "DataZoneStandard")
    capacity               = optional(number, 10)
    version_upgrade_option = optional(string, "NoAutoUpgrade")
    rai_policy_name        = optional(string)
  }))

  validation {
    condition     = alltrue([for d in values(var.deployments) : contains(["DataZoneStandard", "Standard", "DataZoneProvisionedManaged", "ProvisionedManaged"], d.sku_name)])
    error_message = "sku_name must keep processing in the EU: DataZoneStandard, Standard, DataZoneProvisionedManaged or ProvisionedManaged. GlobalStandard / GlobalBatch / GlobalProvisionedManaged are not allowed."
  }

  validation {
    condition     = alltrue([for d in values(var.deployments) : length(trimspace(d.model_version)) > 0])
    error_message = "Pin model_version for every deployment (no floating versions)."
  }
}

variable "private_endpoint_subnet_id" {
  description = "Subnet for the private endpoint. Bring your own: typically a subnet in your ALZ spoke VNet."
  type        = string
}

variable "private_dns_zone_ids" {
  description = <<-EOT
    Resource IDs of the central privatelink.openai.azure.com zone (and, for kind =
    AIServices, privatelink.cognitiveservices.azure.com and privatelink.services.ai.azure.com),
    usually in your ALZ connectivity subscription. Leave empty when Azure Policy
    (DeployIfNotExists) attaches the DNS zone group for you.
  EOT
  type        = list(string)
  default     = []
}

variable "dns_zone_group_managed_by_policy" {
  description = "Set true when an ALZ DeployIfNotExists policy creates the private DNS zone group. Terraform then ignores that drift instead of deleting the policy's record set link on every apply."
  type        = bool
  default     = false
}

variable "inference_principal_ids" {
  description = "Principals (e.g. your app's managed identity) that get the inference-only role 'Cognitive Services OpenAI User', keyed by a stable label."
  type        = map(string)
  default     = {}
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics workspace for audit and request logs (Q10). Required while diagnostics_enabled is true."
  type        = string
  default     = null
}

variable "diagnostics_enabled" {
  description = "Q10: send audit and request logs to log_analytics_workspace_id. On by default. Set false only on purpose and record the missing logs as a Q10 exception. A separate flag because the workspace ID can be unknown until apply, and count can't depend on an unknown value."
  type        = bool
  default     = true
  nullable    = false
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
