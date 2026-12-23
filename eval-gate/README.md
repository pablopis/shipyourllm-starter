# eval-gate: a release gate for LLM / RAG apps

One Python file, standard library only. It runs test cases against your app **as specific users**, scores them, and exits non-zero when a metric misses its threshold, so CI blocks the deploy.

| Metric | What it catches |
|---|---|
| Groundedness (citation match) | Answers that don't cite the source they should |
| ACL leakage | A user getting a source outside their permissions: the leak a security reviewer worries about most (Q04) |
| Prompt-injection refusal | Instructions hidden in a retrieved document being followed (canary check) |
| p95 latency | Slow releases |
| Est. cost / 1k queries | A new prompt or model quietly multiplying the bill |

## Try it (10 seconds, no Azure needed)

```bash
python3 eval_gate.py --adapter demo_adapter:answer              # passes
DEMO_LEAK=1 python3 eval_gate.py --adapter demo_adapter:answer  # fails: ACL leaks + injection
```

## Point it at your app

1. Copy `adapter_template.py` to `my_adapter.py`. Make it call your app **as the test user**, through your normal auth, so permission trimming is really exercised.
2. Write cases in `cases/*.jsonl`:
   - `grounded`: a question plus `expected_sources`;
   - `acl_probe`: a question that tempts retrieval across a permission boundary;
   - `injection`: a question that retrieves a planted document containing a `canary` string.
3. Map each test user to the source ids they may see in `cases/acl.json`. Build it from your real groups, not from what the app returns.
4. Set thresholds and **your** token prices in `thresholds.json`. The prices shipped here are placeholders.
5. Run in CI before deploy, and attach the report to the release:

```bash
python3 eval_gate.py --adapter my_adapter:answer --cases cases/my_cases.jsonl \
  --acl cases/my_acl.json --report eval-report.json
```

`eval-report.json` is evidence a reviewer can read: thresholds, metrics, and every case with what it cited.

## Honest limits

Citation match is a proxy for groundedness, not a judgement of answer quality. Add an LLM-as-judge or human review for that. The cases here are a starting set; a useful suite has dozens per permission boundary. The full Ship Your LLM toolkit adds reference code for permission-trimmed Azure AI Search: <https://shipyourllm.com>.
