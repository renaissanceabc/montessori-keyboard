#!/usr/bin/env node
// Serves apps/site/out (the static export) the way Vercel does for this site: clean URLs
// (/faq -> faq.html), out/404.html with a 404 for anything missing, and the redirects and
// headers from apps/site/vercel.json, so the CSP is live while driving. No dependencies.
//
// node serve.mjs --root <out dir> --port <port> --vercel <vercel.json>
// Every response carries X-Verify-Site-Root and X-Verify-Site-Build so doctor can tell
// that the port belongs to this instance and which build it serves.

import { createServer } from "node:http";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { extname, join, normalize, resolve } from "node:path";

const args = Object.fromEntries(
  process.argv
    .slice(2)
    .reduce((pairs, a, i, all) => (a.startsWith("--") ? [...pairs, [a.slice(2), all[i + 1]]] : pairs), []),
);
const root = resolve(args.root ?? "out");
const port = Number(args.port ?? 4320);
const vercel = args.vercel ? JSON.parse(readFileSync(args.vercel, "utf8")) : {};

const buildId =
  readdirSync(join(root, "_next")).find((d) => d !== "static" && statSync(join(root, "_next", d)).isDirectory()) ??
  "unknown";

// vercel.json sources here are plain paths or regex groups ("/(.*)"), so they read as anchored regexes.
const rule = (source) => new RegExp(`^${source}$`);
const redirects = (vercel.redirects ?? []).map((r) => ({ ...r, re: rule(r.source) }));
const headerRules = (vercel.headers ?? []).map((h) => ({ ...h, re: rule(h.source) }));

const TYPES = {
  ".html": "text/html; charset=utf-8",
  ".txt": "text/plain; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json",
  ".xml": "application/xml",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".woff2": "font/woff2",
  ".woff": "font/woff",
  ".webmanifest": "application/manifest+json",
};

const isFile = (p) => {
  try {
    return statSync(p).isFile();
  } catch {
    return false;
  }
};

function locate(pathname) {
  let decoded;

  try {
    decoded = decodeURIComponent(pathname);
  } catch {
    return null;
  }

  const clean = normalize(decoded).replace(/^(\.\.[/\\])+/, "");
  const base = join(root, clean);

  if (!base.startsWith(root)) return null;

  for (const candidate of [base, `${base}.html`, join(base, "index.html")]) {
    if (isFile(candidate)) return candidate;
  }

  return null;
}

const server = createServer((req, res) => {
  const url = new URL(req.url ?? "/", "http://localhost");
  const headers = { "X-Verify-Site-Root": root, "X-Verify-Site-Build": buildId };

  for (const h of headerRules) {
    if (h.re.test(url.pathname)) for (const { key, value } of h.headers) headers[key] = value;
  }

  const redirect = redirects.find((r) => r.re.test(url.pathname));

  if (redirect) {
    res.writeHead(redirect.permanent ? 308 : 307, { ...headers, Location: redirect.destination });
    res.end();

    return;
  }

  const file = locate(url.pathname);
  const status = file ? 200 : 404;
  const served = file ?? join(root, "404.html");
  const body = readFileSync(served);
  const type = TYPES[extname(served)] ?? "application/octet-stream";

  res.writeHead(status, { ...headers, "Content-Type": type, "Cache-Control": "no-store" });
  res.end(req.method === "HEAD" ? undefined : body);
  console.log(`${status} ${req.method} ${url.pathname}`);
});

server.listen(port, "127.0.0.1", () => {
  console.log(`verify-site serving ${root} (build ${buildId}) at http://127.0.0.1:${port}`);
});
