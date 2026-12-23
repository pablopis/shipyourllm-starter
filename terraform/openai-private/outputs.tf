output "id" {
  description = "Resource ID of the Azure OpenAI account."
  value       = azurerm_cognitive_account.this.id
}

output "endpoint" {
  description = "Endpoint URL. Resolves to the private endpoint IP from inside your VNet."
  value       = azurerm_cognitive_account.this.endpoint
}

output "principal_id" {
  description = "System-assigned identity of the account (e.g. for AI Search or Key Vault access)."
  value       = azurerm_cognitive_account.this.identity[0].principal_id
}

output "deployment_names" {
  description = "Deployment names to call from your app."
  value       = [for d in azurerm_cognitive_deployment.this : d.name]
}

output "private_endpoint_ip" {
  description = "Private IP of the endpoint, for the Q07 in-VNet DNS check."
  value = one(concat(
    azurerm_private_endpoint.this[*].private_service_connection[0].private_ip_address,
    azurerm_private_endpoint.policy_managed_dns[*].private_service_connection[0].private_ip_address,
  ))
}
