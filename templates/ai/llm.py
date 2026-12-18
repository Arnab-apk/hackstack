"""Minimal OpenAI-compatible chat client with a safe mock fallback.

Works with OpenAI, OpenRouter, Groq, Together, Ollama (base URL ending /v1), etc.
Set LLM_BASE_URL, LLM_API_KEY, LLM_MODEL in .env (loaded automatically).
Without a key, returns a deterministic mock reply so the demo never breaks.
"""
from __future__ import annotations

import json
import os
import time
import urllib.error
import urllib.request
from pathlib import Path


def load_env(path: Path | None = None) -> None:
    path = path or Path(__file__).with_name(".env")
    if not path.exists():
        return
    for raw in path.read_text().splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        os.environ.setdefault(key.strip(), value.strip().strip('"').strip("'"))


load_env()


def config() -> dict:
    base = os.environ.get("LLM_BASE_URL", "https://api.openai.com/v1").rstrip("/")
    return {
        "base_url": base,
        "api_key": os.environ.get("LLM_API_KEY", ""),
        "model": os.environ.get("LLM_MODEL", "gpt-4o-mini"),
    }


def is_mock() -> bool:
    return not config()["api_key"]


def mock_reply(messages: list[dict]) -> str:
    last = next((m["content"] for m in reversed(messages) if m.get("role") == "user"), "")
    return f"[mock] I heard: {last[:200]}. Add LLM_API_KEY to .env for a live answer."


def chat(messages: list[dict], *, temperature: float = 0.2, retries: int = 2) -> dict:
    """Return {"reply": str, "mode": "live"|"mock", "model": str}."""
    cfg = config()
    if not cfg["api_key"]:
        return {"reply": mock_reply(messages), "mode": "mock", "model": "mock"}

    payload = json.dumps(
        {"model": cfg["model"], "messages": messages, "temperature": temperature}
    ).encode()
    url = f"{cfg['base_url']}/chat/completions"
    last_err: Exception | None = None

    for attempt in range(retries + 1):
        req = urllib.request.Request(
            url,
            data=payload,
            headers={
                "content-type": "application/json",
                "authorization": f"Bearer {cfg['api_key']}",
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=45) as res:
                data = json.loads(res.read())
            reply = data["choices"][0]["message"]["content"]
            return {"reply": reply, "mode": "live", "model": cfg["model"]}
        except (urllib.error.URLError, TimeoutError, KeyError, json.JSONDecodeError) as err:
            last_err = err
            time.sleep(0.6 * (attempt + 1))

    return {
        "reply": f"[fallback] model call failed ({last_err}); demo continues in mock mode.",
        "mode": "mock",
        "model": "mock",
    }
