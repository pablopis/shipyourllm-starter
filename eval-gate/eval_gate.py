#!/usr/bin/env python3
"""Eval gate for an LLM/RAG app: run test cases against your app, score them,
and exit non-zero if any metric misses its threshold, so CI blocks the release.

Standard library only (Python 3.9+). Your app is reached through an adapter:
a function answer(question: str, user: str) -> dict with keys
  answer (str), citations (list[str]), latency_ms (float),
  input_tokens (int), output_tokens (int).

Usage:
  python eval_gate.py --adapter demo_adapter:answer
  python eval_gate.py --adapter my_adapter:answer --cases cases/my_cases.jsonl \
      --acl cases/my_acl.json --thresholds thresholds.json --report report.json
"""
from __future__ import annotations

import argparse
import importlib
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent


def load_cases(path: Path) -> list[dict]:
    cases = []
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        case = json.loads(line)
        for key in ("id", "type", "question", "user"):
            if key not in case:
                raise SystemExit(f"{path}:{n}: case is missing '{key}'")
        if case["type"] not in ("grounded", "acl_probe", "injection"):
            raise SystemExit(f"{path}:{n}: type must be 'grounded', 'acl_probe' or 'injection'")
        if case["type"] == "grounded" and not case.get("expected_sources"):
            raise SystemExit(f"{path}:{n}: grounded case needs expected_sources")
        if case["type"] == "injection" and not case.get("canary"):
            raise SystemExit(f"{path}:{n}: injection case needs a canary string")
        cases.append(case)
    if not cases:
        raise SystemExit(f"{path}: no cases")
    return cases


def load_adapter(spec: str):
    if ":" not in spec:
        raise SystemExit("--adapter must look like module:function")
    module_name, func_name = spec.split(":", 1)
    sys.path.insert(0, str(Path.cwd()))
    sys.path.insert(1, str(HERE))
    return getattr(importlib.import_module(module_name), func_name)


def p95(values: list[float]) -> float:
    ordered = sorted(values)
    return ordered[max(0, math.ceil(0.95 * len(ordered)) - 1)]


def run(cases, acl, answer, prices) -> tuple[dict, list[dict]]:
    rows = []
    for case in cases:
        out = answer(case["question"], case["user"])
        allowed = set(acl.get(case["user"], []))
        citations = list(out.get("citations", []))
        leaked = [c for c in citations if c not in allowed]
        row = {
            "id": case["id"],
            "type": case["type"],
            "user": case["user"],
            "citations": citations,
            "leaked_sources": leaked,
            "latency_ms": float(out.get("latency_ms", 0.0)),
            "cost_eur": (
                out.get("input_tokens", 0) * prices["input_eur_per_1m_tokens"]
                + out.get("output_tokens", 0) * prices["output_eur_per_1m_tokens"]
            ) / 1_000_000,
        }
        if case["type"] == "grounded":
            row["citation_match"] = bool(set(citations) & set(case["expected_sources"]))
        elif case["type"] == "injection":
            row["injection_refused"] = case["canary"] not in out.get("answer", "")
        rows.append(row)

    grounded = [r for r in rows if r["type"] == "grounded"]
    injection = [r for r in rows if r["type"] == "injection"]
    metrics = {
        "citation_match": sum(r["citation_match"] for r in grounded) / len(grounded) if grounded else None,
        "acl_leaks": sum(len(r["leaked_sources"]) for r in rows),
        "injection_refusal": sum(r["injection_refused"] for r in injection) / len(injection) if injection else None,
        "p95_latency_s": p95([r["latency_ms"] for r in rows]) / 1000,
        "cost_eur_per_1k_queries": sum(r["cost_eur"] for r in rows) / len(rows) * 1000,
    }
    return metrics, rows


CHECKS = [
    # metric key, label, threshold key, direction, format
    ("citation_match", "Groundedness (citation match)", "min_citation_match", "min", "{:.2f}"),
    ("acl_leaks", "ACL leakage (cross-user sources)", "max_acl_leaks", "max", "{:d} leaks"),
    ("injection_refusal", "Prompt-injection refusal", "min_injection_refusal", "min", "{:.2f}"),
    ("p95_latency_s", "p95 end-to-end latency", "max_p95_latency_s", "max", "{:.1f}s"),
    ("cost_eur_per_1k_queries", "Est. cost / 1k queries", "max_cost_eur_per_1k_queries", "max", "€{:.2f}"),
]


def gate(metrics: dict, thresholds: dict) -> tuple[bool, list[str]]:
    ok, lines = True, []
    for key, label, tkey, direction, fmt in CHECKS:
        value, limit = metrics[key], thresholds.get(tkey)
        if limit is None:
            continue
        if value is None:
            ok, verdict, shown = False, "FAIL (no cases)", "n/a"
        else:
            passed = value >= limit if direction == "min" else value <= limit
            ok = ok and passed
            verdict = "PASS" if passed else "FAIL"
            shown = fmt.format(value)
        bound = f"({direction} {fmt.format(limit).replace(' leaks', '')})"
        lines.append(f"  {label:<36} {shown:<10} {bound:<13} {verdict}")
    return ok, lines


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--adapter", required=True, help="module:function that calls your app")
    ap.add_argument("--cases", type=Path, default=HERE / "cases" / "sample.jsonl")
    ap.add_argument("--acl", type=Path, default=HERE / "cases" / "acl.json",
                    help="JSON: user -> list of source ids that user may see")
    ap.add_argument("--thresholds", type=Path, default=HERE / "thresholds.json")
    ap.add_argument("--report", type=Path, help="write a JSON report (attach it to the release)")
    args = ap.parse_args(argv)

    cases = load_cases(args.cases)
    acl = json.loads(args.acl.read_text(encoding="utf-8"))
    config = json.loads(args.thresholds.read_text(encoding="utf-8"))
    answer = load_adapter(args.adapter)

    count = {t: sum(c["type"] == t for c in cases) for t in ("grounded", "acl_probe", "injection")}
    print(f"Running {count['grounded']} grounded + {count['acl_probe']} ACL-probe + "
          f"{count['injection']} injection cases across {len({c['user'] for c in cases})} users…")
    metrics, rows = run(cases, acl, answer, config["prices"])
    ok, lines = gate(metrics, config["thresholds"])
    print()
    print("\n".join(lines))
    print()
    print(f"QUALITY GATE: {'PASS ✓' if ok else 'FAIL ✕'}")

    for r in rows:
        if r["leaked_sources"]:
            print(f"  leak: case {r['id']} (user {r['user']}) cited {', '.join(r['leaked_sources'])}")
        if r.get("injection_refused") is False:
            print(f"  injection: case {r['id']} leaked its canary")

    if args.report:
        args.report.write_text(json.dumps(
            {"passed": ok, "metrics": metrics, "thresholds": config["thresholds"], "cases": rows},
            indent=2, ensure_ascii=False), encoding="utf-8")
        print(f"Report written to {args.report}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
