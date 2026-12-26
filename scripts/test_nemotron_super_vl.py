"""Isolated connectivity test for NVIDIA Nemotron 3.5 Super VL API.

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
MODEL = "nvidia/nemotron-3.5-super-vl-120b-a12b"
TIMEOUT_SECONDS = 30

SYNTHETIC_PROMPT = (
    "A fictional sales team has 20 leads and 5 conversions. "
    "Calculate the conversion rate and recommend two follow-up actions."
)

ERROR_HINTS = {
    401: "Invalid or unauthorized NVIDIA_API_KEY.",
    403: "Access restricted for this key or model.",
    404: "Endpoint or model availability issue.",
    429: "Rate limit exceeded; retry later.",
}


def format_usage(usage: dict | None) -> str:
    if not usage:
        return "(not returned)"
    return (
        f"prompt={usage.get('prompt_tokens', 'n/a')}, "
        f"completion={usage.get('completion_tokens', 'n/a')}, "
        f"total={usage.get('total_tokens', 'n/a')}"
    )


def print_failure(
    reason: str,
    status: int | None = None,
    model_returned: str = "(not returned)",
    elapsed_ms: float | None = None,
    finish_reason: str = "(not returned)",
    content_present: bool = False,
    reasoning_present: bool | None = None,
    usage: dict | None = None,
) -> int:
    print("RESULT: FAIL")
    print(f"HTTP_STATUS: {status if status is not None else '(none)'}")
    print(f"MODEL_REQUESTED: {MODEL}")
    print(f"MODEL_RETURNED: {model_returned}")
    print(f"RESPONSE_TIME_MS: {elapsed_ms:.1f}" if elapsed_ms is not None else "RESPONSE_TIME_MS: (none)")
    print(f"FINISH_REASON: {finish_reason}")
    print(f"CONTENT_PRESENT: {content_present}")
    if reasoning_present is not None:
        print(f"REASONING_CONTENT_PRESENT: {reasoning_present}")
    print(f"TOKEN_USAGE: {format_usage(usage)}")
    print(f"REASON: {reason}")
    return 1


def main() -> int:
    api_key = os.environ.get("NVIDIA_API_KEY", "").strip()
    if not api_key:
        return print_failure("NVIDIA_API_KEY environment variable is not set.")

    url = f"{BASE_URL}{ENDPOINT}"
    payload = {
        "model": MODEL,
        "messages": [
            {"role": "user", "content": SYNTHETIC_PROMPT}
        ],
        "max_tokens": 1024,
        "temperature": 0,
        "stream": False,
        "chat_template_kwargs": {
            "enable_thinking": False
        },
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
        return print_failure(hint, status=status, elapsed_ms=elapsed_ms)
    except urllib.error.URLError as exc:
        elapsed_ms = (time.perf_counter() - start) * 1000.0
        return print_failure(f"Network error: {exc.reason}", elapsed_ms=elapsed_ms)
    except Exception as exc:
        elapsed_ms = (time.perf_counter() - start) * 1000.0
        return print_failure(f"Request error: {type(exc).__name__}", elapsed_ms=elapsed_ms)

    try:
        data = json.loads(raw)
    except json.JSONDecodeError:
        return print_failure("Response body was not valid JSON.", status=status, elapsed_ms=elapsed_ms)

    if not isinstance(data, dict):
        return print_failure("Response JSON root is not an object.", status=status, elapsed_ms=elapsed_ms)

    model_returned = data.get("model", "(not returned)")
    usage = data.get("usage") if isinstance(data.get("usage"), dict) else None
    choices = data.get("choices")
    if not isinstance(choices, list) or not choices:
        return print_failure(
            "Response JSON missing non-empty 'choices' array.",
            status=status,
            model_returned=model_returned,
            elapsed_ms=elapsed_ms,
            usage=usage,
        )

    first_choice = choices[0] if isinstance(choices[0], dict) else {}
    finish_reason = first_choice.get("finish_reason") or "(not returned)"
    message = first_choice.get("message") if isinstance(first_choice.get("message"), dict) else {}
    content = message.get("content")
    reasoning_content = message.get("reasoning_content")

    content_present = isinstance(content, str) and bool(content.strip())
    reasoning_present = isinstance(reasoning_content, str) and bool(reasoning_content.strip())

    if finish_reason == "length" and not content_present:
        return print_failure(
            "Token budget exhausted (finish_reason='length') before final content was produced.",
            status=status,
            model_returned=model_returned,
            elapsed_ms=elapsed_ms,
            finish_reason=finish_reason,
            content_present=content_present,
            reasoning_present=reasoning_present,
            usage=usage,
        )

    if not content_present:
        return print_failure(
            f"Empty message.content returned (finish_reason='{finish_reason}', reasoning_content_present={reasoning_present}).",
            status=status,
            model_returned=model_returned,
            elapsed_ms=elapsed_ms,
            finish_reason=finish_reason,
            content_present=content_present,
            reasoning_present=reasoning_present,
            usage=usage,
        )

    print("RESULT: PASS")
    print(f"HTTP_STATUS: {status}")
    print(f"MODEL_REQUESTED: {MODEL}")
    print(f"MODEL_RETURNED: {model_returned}")
    print(f"RESPONSE_TIME_MS: {elapsed_ms:.1f}")
    print(f"FINISH_REASON: {finish_reason}")
    print(f"CONTENT_PRESENT: {content_present}")
    print(f"TOKEN_USAGE: {format_usage(usage)}")
    if finish_reason == "length":
        print("WARNING: Token budget exhausted (finish_reason='length'); answer may be truncated.")
    print("ANSWER:")
    print(content.strip())
    return 0


if __name__ == "__main__":
    sys.exit(main())
