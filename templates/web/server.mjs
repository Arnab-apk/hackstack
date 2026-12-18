import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL(".", import.meta.url));
const port = Number(process.env.PORT || 3000);

const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
};

const server = createServer(async (req, res) => {
  const url = new URL(req.url, `http://${req.headers.host}`);

  if (url.pathname === "/api/health") {
    return json(res, 200, { ok: true, uptime: process.uptime() });
  }
  if (url.pathname === "/api/hello") {
    return json(res, 200, { message: "Hello from {{NAME}}", at: new Date().toISOString() });
  }
  if (url.pathname.startsWith("/api/")) {
    return json(res, 404, { error: "not found" });
  }

  const rel = url.pathname === "/" ? "index.html" : url.pathname.slice(1);
  const file = normalize(join(root, rel));
  if (!file.startsWith(root)) return json(res, 403, { error: "forbidden" });

  try {
    const body = await readFile(file);
    res.writeHead(200, { "content-type": types[extname(file)] || "application/octet-stream" });
    res.end(body);
  } catch {
    json(res, 404, { error: "not found" });
  }
});

function json(res, code, payload) {
  res.writeHead(code, { "content-type": "application/json; charset=utf-8" });
  res.end(JSON.stringify(payload));
}

server.listen(port, () => {
  console.log(`{{NAME}} running at http://localhost:${port}`);
});
