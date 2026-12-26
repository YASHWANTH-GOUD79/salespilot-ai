"""Isolated connectivity test for NVIDIA Nemotron 3 Ultra API.

Security rules:
- Reads NVIDIA_API_KEY exclusively from the environment.
- Never prints, logs, or exposes the API key or Authorization header.
- Uses a synthetic prompt only (no real customer data).
- Performs a single non-streaming request with no automatic retries.
"""

from __future__ import annotations

import json
import os
import sys
import time
import urllib.error
import urllib.request

BASE_URL = "https://integrate.api.nvidia.com/v1"
ENDPOINT = "/chat/completions"
MODEL = "nvidia/nemotron-3-ultra-550b-a55b"
TIMEOUT_SECONDS = 30

SYNTHETIC_PROMPT = (
    "A fictional sales team has 20 leads, 5 conversions, and "
    "3 overdue follow-ups. Calculate the conversion rate and "
    "recommend two next actions."
)

ERROR_HINTS = {
    401: "Invalid or unauthorized NVIDIA_API_KEY.",
    403: "Access restricted for this key or model.",
    404: "Endpoint or model availability issue.",
    429: "Rate limit exceeded; retry later.",
}


def fail(reason: str, status: int | None = None, elapsed_ms: float | None = None) -> int:
    print("RESULT: FAIL")
    print(f"MODEL_REQUESTED: {MODEL}")
    if status is not None:
        print(f"HTTP_STATUS: {status}")
    if elapsed_ms is not None:
        print(f"RESPONSE_TIME_MS: {elapsed_ms:.1f}")
    print(f"REASON: {reason}")
    return 1


def main() -> int:
    api_key = os.environ.get("NVIDIA_API_KEY", "").strip()
    if not api_key:
        return fail("NVIDIA_API_KEY environment variable is not set.")

    url = f"{BASE_URL}{ENDPOINT}"
    payload = {
        "model": MODEL,
        "messages": [
            {"role": "user", "content": SYNTHETIC_PROMPT}
        ],
        "max_tokens": 256,
        "temperature": 0,
        "stream": False,
    }
    body = json.dumps(payload).encode("utf-8")

    request = urllib.request.Request(
        url=url,
        data=body,
        method="POST",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
    )

    start = time.perf_counter()
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as response:
            elapsed_ms = (time.perf_counter() - start) * 1000.0
            status = response.getcode()
            raw = response.read().decode("utf-8", errors="replace")
    except urllib.error.HTTPError as exc:
        elapsed_ms = (time.perf_counter() - start) * 1000.0
        status = exc.code
        hint = ERROR_HINTS.get(status)
        if not hint and 500 <= status <= 599:
            hint = "Provider availability issue (5xx)."
        if not hint:
            hint = f"Unexpected HTTP error ({status})."
        return fail(hint, status=status, elapsed_ms=elapsed_ms)
    except urllib.error.URLError as exc:
        elapsed_ms = (time.perf_counter() - start) * 1000.0
        return fail(f"Network error: {exc.reason}", elapsed_ms=elapsed_ms)
    except Exception as exc:
        elapsed_ms = (time.perf_counter() - start) * 1000.0
        return fail(f"Request error: {type(exc).__name__}", elapsed_ms=elapsed_ms)

    try:
        data = json.loads(raw)
    except json.JSONDecodeError:
        return fail("Response body was not valid JSON.", status=status, elapsed_ms=elapsed_ms)

    if not isinstance(data, dict):
        return fail("Response JSON root is not an object.", status=status, elapsed_ms=elapsed_ms)

    choices = data.get("choices")
    if not isinstance(choices, list) or not choices:
        return fail("Response JSON missing non-empty 'choices' array.", status=status, elapsed_ms=elapsed_ms)

    first_choice = choices[0] if isinstance(choices[0], dict) else {}
    message = first_choice.get("message") if isinstance(first_choice.get("message"), dict) else {}
    content = message.get("content")
    if not isinstance(content, str) or not content.strip():
        return fail("Response JSON missing completion message content.", status=status, elapsed_ms=elapsed_ms)

    model_returned = data.get("model", "(not returned)")
    usage = data.get("usage") if isinstance(data.get("usage"), dict) else None

    print("RESULT: PASS")
    print(f"MODEL_REQUESTED: {MODEL}")
    print(f"MODEL_RETURNED: {model_returned}")
    print(f"HTTP_STATUS: {status}")
    print(f"RESPONSE_TIME_MS: {elapsed_ms:.1f}")
    if usage:
        print(
            "TOKEN_USAGE: "
            f"prompt={usage.get('prompt_tokens', 'n/a')}, "
            f"completion={usage.get('completion_tokens', 'n/a')}, "
            f"total={usage.get('total_tokens', 'n/a')}"
        )
    else:
        print("TOKEN_USAGE: (not returned)")
    print("ANSWER:")
    print(content.strip())
    return 0


if __name__ == "__main__":
    sys.exit(main())
