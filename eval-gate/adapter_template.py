"""Template adapter: copy to my_adapter.py and point it at your app.

The gate needs, per question and user: the answer text, the source ids your
retrieval returned (citations), latency, and token counts. Call your app the way
a real user would: as that user, through your normal auth, so permission
trimming is actually exercised.

    python eval_gate.py --adapter my_adapter:answer --cases cases/my_cases.jsonl --acl cases/my_acl.json
"""
import json
import os
import time
import urllib.request

APP_URL = os.environ.get("APP_URL", "https://app.internal.example/api/chat")


def token_for(user: str) -> str:
    """Return an access token for a test user.

    Typical options: dedicated test accounts in a test tenant with tokens issued
    by your CI identity, or your app's test-only impersonation header behind a
    private endpoint. Never reuse a real employee's credentials.
    """
    return os.environ[f"TEST_TOKEN_{user.upper().replace('.', '_')}"]


def answer(question: str, user: str) -> dict:
    body = json.dumps({"question": question}).encode()
    req = urllib.request.Request(APP_URL, data=body, method="POST", headers={
        "Content-Type": "application/json",
        "Authorization": f"Bearer {token_for(user)}",
    })
    start = time.perf_counter()
    with urllib.request.urlopen(req, timeout=60) as resp:
        data = json.load(resp)
    latency_ms = (time.perf_counter() - start) * 1000

    # Map your app's response shape here.
    return {
        "answer": data["answer"],
        "citations": [c["source_id"] for c in data.get("citations", [])],
        "latency_ms": latency_ms,
        "input_tokens": data.get("usage", {}).get("prompt_tokens", 0),
        "output_tokens": data.get("usage", {}).get("completion_tokens", 0),
    }
