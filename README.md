# Ship Your LLM: free starter

Small, working pieces of the [Ship Your LLM](https://shipyourllm.com) toolkit under the MIT licence, so you can judge the engineering quality before you buy anything.

| Folder | What it is | Check it in |
|---|---|---|
| [`terraform/openai-private`](terraform/openai-private) | Azure OpenAI with API keys disabled, no public access, EU-only processing (`DataZoneStandard`), and a private endpoint that plugs into **your** Azure Landing Zone (your spoke subnet, your central Private DNS zone or ALZ `DeployIfNotExists` policy) | `terraform test`: 11 mocked checks, no Azure credentials needed |
| [`eval-gate`](eval-gate) | A stdlib-only CI release gate for RAG apps: citation match, cross-user ACL leaks, prompt-injection canaries, p95 latency, cost per 1k queries | `python3 eval_gate.py --adapter demo_adapter:answer` |
| [`architecture/eu-llm-alz-spoke.drawio`](architecture/eu-llm-alz-spoke.drawio) | Reference EU Azure Landing Zone spoke architecture diagram (open in draw.io Desktop or VS Code `hediet.vscode-drawio`) | Visual reference for your security review |

Both runnable pieces map directly to the free [15-question EU security-review checklist](https://shipyourllm.com/#checklist): the module answers Q01, Q02, Q06, Q07 and Q11, and the eval gate produces evidence for Q04.

CI (`.github/workflows/ci.yml`) runs `terraform fmt`, `validate` and `test`, and both eval-gate demos (one must pass, one must fail).

> Looking for the full EU ALZ stack (`ai-search-private`, `key-vault-private`, Entra-JWT `apim-ai-gateway`, `observability`, `policy-guardrails`, the `diagram2tf` draw.io-to-Terraform compiler, Q04 Entra OBO/ACL RAG reference, Q07 DNS verifier, and GDPR/DPIA evidence templates)? Those ship in the paid **Ship Your LLM** toolkit at <https://shipyourllm.com>.

Requirements: Terraform ≥ 1.7 (`azurerm` 4.x) and Python ≥ 3.9. Terraform only; there is no Bicep version.

Licence: MIT. Use it in your own and client projects.
