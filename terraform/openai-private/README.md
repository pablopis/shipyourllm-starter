# openai-private: Azure OpenAI that passes the first security-review questions

A small Terraform module (azurerm 4.x) that deploys Azure OpenAI the way EU security reviewers expect.
It is a free sample of the Ship Your LLM toolkit.

| Checklist question | What the module does | Proven by |
|---|---|---|
| Q01: Are API keys disabled? | `local_auth_enabled = false` | `tests/guardrails.tftest.hcl` |
| Q02: Is the inference identity least-privilege? | Only `Cognitive Services OpenAI User`, scoped to this account | test `inference_role_is_least_privilege` |
| Q06: Is public network access off? | `public_network_access_enabled = false`, network ACL default `Deny` | test `keys_disabled_and_no_public_access` |
| Q07: Does DNS resolve privately? | Private endpoint linked to **your** central `privatelink.openai.azure.com` zone, or left to your ALZ policy | tests `byo_dns_*`, `alz_policy_managed_dns` |
| Q11: Where is inference processed? | EU regions only; `GlobalStandard` and other Global SKUs are rejected at plan time | tests `rejects_global_sku`, `rejects_non_eu_region` |

## Fits an existing landing zone

The module creates **no VNet and no DNS zones**. You pass in:

- `private_endpoint_subnet_id`: a subnet in your spoke VNet;
- `private_dns_zone_ids`: the zone in your connectivity subscription, **or**
- `dns_zone_group_managed_by_policy = true` if an ALZ `DeployIfNotExists` policy attaches DNS zone groups. Terraform then ignores that drift instead of fighting the policy on every apply.
- `log_analytics_workspace_id`: your central workspace, for audit logs. Set `diagnostics_enabled = false` to go without.

## Usage

```hcl
module "openai" {
  source = "./terraform/openai-private"

  name                       = "aoai-llm-prod-swc"
  resource_group_name        = "rg-llm-prod-swc"
  location                   = "swedencentral"
  private_endpoint_subnet_id = var.private_endpoint_subnet_id
  private_dns_zone_ids       = [var.openai_private_dns_zone_id]
  log_analytics_workspace_id = var.log_analytics_workspace_id # audit logs (Q10)

  deployments = {
    chat = { model_name = "gpt-5.1", model_version = "2025-11-13", sku_name = "DataZoneStandard" }
  }

  inference_principal_ids = { app = azurerm_user_assigned_identity.app.principal_id }
}
```

A complete example is in [`examples/alz-spoke`](examples/alz-spoke/main.tf).

**Model versions are pinned on purpose** (`version_upgrade_option = "NoAutoUpgrade"`). When Microsoft retires a version, you find out from a failed plan or the retirement notice, not from changed behaviour in production. Check [model retirements](https://learn.microsoft.com/azure/foundry/openai/concepts/model-retirement-schedule) and regional availability before deploying.

## Test it yourself, no Azure credentials needed

```bash
terraform init -backend=false
terraform test        # 11 plan-level checks against a mocked provider
```

## Evidence for your reviewer

After `apply`, run this from a VM inside the VNet (answers Q07):

```bash
nslookup aoai-llm-prod-swc.openai.azure.com   # expect a private IP, compare with the private_endpoint_ip output
```

## Not covered here

This module doesn't cover AI Search, Key Vault, the APIM gateway, egress rules, permission-trimmed retrieval or the GDPR evidence pack. Those are in the full toolkit: <https://shipyourllm.com>.
