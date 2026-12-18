"""{{NAME}} — tiny AI app server (stdlib only).

Run: ./run.sh   (or python3 app.py)
"""
from __future__ import annotations

import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from llm import chat, config, is_mock

PORT = int(os.environ.get("PORT", "8000"))
SYSTEM_PROMPT = "You are a concise, helpful hackathon demo assistant. Answer in 3 sentences or fewer."

PAGE = """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{{NAME}}</title>
<style>
:root{color-scheme:dark}body{margin:0;background:#0b0d12;color:#e8ecf4;font:16px/1.5 system-ui,sans-serif}
main{width:min(760px,92vw);margin:8vh auto}h1{margin:0 0 .3rem}p{color:#96a0b5;margin:0 0 1.5rem}
textarea{width:100%;min-height:90px;background:#141821;color:#e8ecf4;border:1px solid #232a38;border-radius:12px;padding:.8rem;font:inherit}
button{margin-top:.6rem;background:#1b2b4a;border:1px solid #3b5f9e;color:#e8ecf4;padding:.55rem .95rem;border-radius:10px;font:inherit;cursor:pointer}
pre{white-space:pre-wrap;background:#0d1119;border:1px solid #232a38;border-radius:12px;padding:.9rem;margin-top:1rem;min-height:3rem}
small{color:#96a0b5}
</style></head><body><main>
<h1>{{NAME}}</h1><p>Ask something. Swap the system prompt and UI to fit your idea.</p>
<textarea id="q" placeholder="What should we build this weekend?"></textarea><br>
<button id="go">Ask</button> <small id="mode"></small>
<pre id="a">…</pre>
</main><script>
let mode = "";
document.querySelector("#go").onclick = async () => {
  const a = document.querySelector("#a");
  a.textContent = "thinking…";
  try {
    const res = await fetch("/api/chat", {method:"POST", headers:{"content-type":"application/json"}, body: JSON.stringify({message: document.querySelector("#q").value})});
    const data = await res.json();
    a.textContent = data.reply || JSON.stringify(data);
    document.querySelector("#mode").textContent = data.mode === "mock" ? "mock mode (no API key)" : "model: " + data.model;
  } catch (e) { a.textContent = "error: " + e.message; }
};
</script></body></html>"""


class Handler(BaseHTTPRequestHandler):
    def _send(self, code: int, payload: dict) -> None:
        body = json.dumps(payload).encode()
        self.send_response(code)
        self.send_header("content-type", "application/json; charset=utf-8")
        self.send_header("content-length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _html(self, code: int, html: str) -> None:
        body = html.encode()
        self.send_response(code)
        self.send_header("content-type", "text/html; charset=utf-8")
        self.send_header("content-length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        if self.path == "/":
            self._html(200, PAGE)
        elif self.path == "/health":
            self._send(200, {"ok": True, "mode": "mock" if is_mock() else "live", "model": config()["model"]})
        else:
            self._send(404, {"error": "not found"})

    def do_POST(self) -> None:
        if self.path != "/api/chat":
            self._send(404, {"error": "not found"})
            return
        length = int(self.headers.get("content-length", "0"))
        try:
            body = json.loads(self.rfile.read(length) or b"{}")
            message = str(body.get("message", "")).strip()
        except (json.JSONDecodeError, AttributeError):
            self._send(400, {"error": "invalid json"})
            return
        if not message:
            self._send(400, {"error": "message is required"})
            return
        messages = [
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": message},
        ]
        self._send(200, chat(messages))

    def log_message(self, fmt: str, *args) -> None:
        print(f"{self.address_string()} {fmt % args}")


if __name__ == "__main__":
    print(f"{{NAME}} listening on http://localhost:{PORT}  ({'mock' if is_mock() else 'live'} mode)")
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
