#!/usr/bin/env node
// Load pages at fixed widths, with touch emulation on phone and tablet widths, on a fast and a
// throttled 3G connection. Save screenshots and report what usually looks broken or feels off.
//
// node capture.mjs --base http://localhost:3000 --paths / /pricing --out .qa/2026-11-11/scan --label scan \
//   [--widths 320,375,390,768,1024,1280,1440] [--network 3g|slow-3g|none] [--cpu 4] \
//   [--steps steps.mjs] [--selector '#menu'] [--browser chromium|webkit]
//
// --label names the run: "scan" to look, then "before" and "after" for one fix. Use the same flags for
// before and after, so the two screenshots differ only by the fix.
// --steps is a module whose default export is `async (page, { width, touch }) => {}`. It runs after
// load and before the screenshot, to open a menu or fill a form. --selector clips to one element.
// Throttling uses the Chrome DevTools protocol, so --browser webkit skips the 3G pass.
//
// Writes <out>/<page>-<width>-<label>.png (fast connection, after load), <page>-<width>-<label>-3g-<ms>.png
// (what a 3G visitor sees at that moment), and report.json. Exits 0; read the report.
import { createRequire } from "node:module";
import { mkdirSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

// Resolve playwright from the script's repo, or else from the directory you run it in.
const pw = await import("playwright").catch(() => createRequire(join(process.cwd(), "noop.js"))("playwright"));

const argv = process.argv.slice(2);
const args = {};
for (let i = 0; i < argv.length; i++) {
  if (!argv[i].startsWith("--")) continue;
  const key = argv[i].slice(2), values = [];
  while (argv[i + 1] !== undefined && !argv[i + 1].startsWith("--")) values.push(argv[++i]);
  args[key] = values.length > 1 ? values : (values[0] ?? "1");
}
if (!args.base || !args.out) {
  console.error("usage: capture.mjs --base URL --paths / /other --out DIR [--label scan] [--widths 320,375,...] [--network 3g|slow-3g|none] [--cpu 4] [--steps steps.mjs] [--selector CSS] [--browser chromium|webkit]");
  process.exit(2);
}

const paths = [args.paths ?? "/"].flat();
const widths = (args.widths ?? "320,375,390,768,1024,1280,1440").split(",").map(Number);
const label = args.label ?? "scan";
const browserName = args.browser ?? "chromium";
// Chrome DevTools presets. "3g" is the one DevTools now calls 3G (formerly Fast 3G).
const networks = {
  "3g": { latency: 562.5, downloadThroughput: (1.6 * 1000 * 1000 / 8) * 0.9, uploadThroughput: (750 * 1000 / 8) * 0.9 },
  "slow-3g": { latency: 2000, downloadThroughput: (500 * 1000 / 8) * 0.8, uploadThroughput: (500 * 1000 / 8) * 0.8 },
};
const network = args.network ?? "3g";
if (network !== "none" && !networks[network]) { console.error(`unknown --network ${network}`); process.exit(2); }
const cpu = Number(args.cpu ?? 4);
const steps = args.steps ? (await import(pathToFileURL(resolve(args.steps)).href)).default : null;
const filmstrip = [1000, 2000, 4000, 8000];
mkdirSync(args.out, { recursive: true });

// Phones and tablets get touch, a coarse pointer and no hover, as a real one reports.
const profile = (width) => {
  const touch = width < 1280;
  const height = width < 768 ? 812 : width < 1280 ? 1024 : 900;
  return { touch, options: { viewport: { width, height }, deviceScaleFactor: width < 768 ? 2 : 1, hasTouch: touch, isMobile: touch && browserName === "chromium" } };
};

// Runs in the page after load. Each check is something a person notices on a phone or a slow line.
const inspect = (touch) => {
  const out = { overflowX: null, smallTargets: [], smallInputs: [], hoverOnly: 0, fixedCover: [], unsizedImages: [] };
  const doc = document.documentElement;
  const label = (el) => (el.getAttribute("aria-label") || el.textContent || el.getAttribute("placeholder") || el.getAttribute("name") || el.tagName).trim().replace(/\s+/g, " ").slice(0, 40);
  const where = (el) => { const r = el.getBoundingClientRect(); return { x: Math.round(r.left + scrollX), y: Math.round(r.top + scrollY), w: Math.round(r.width), h: Math.round(r.height) }; };
  const path = (el) => { const parts = []; for (let e = el; e && e !== document.body && parts.length < 4; e = e.parentElement) parts.unshift(e.tagName.toLowerCase() + (e.id ? `#${e.id}` : e.classList[0] ? `.${e.classList[0]}` : "")); return parts.join(" > "); };
  if (doc.scrollWidth > doc.clientWidth + 1) {
    const wide = [...document.body.querySelectorAll("*")].filter((el) => el.getBoundingClientRect().right > doc.clientWidth + 1 && getComputedStyle(el).position !== "fixed");
    const outermost = wide.filter((el) => !wide.includes(el.parentElement)).slice(0, 5);
    out.overflowX = { scrollWidth: doc.scrollWidth, clientWidth: doc.clientWidth, culprits: outermost.map((el) => ({ el: path(el), right: Math.round(el.getBoundingClientRect().right) })) };
  }
  if (touch) {
    for (const el of document.querySelectorAll("a[href], button, input:not([type=hidden]), select, textarea, [role=button], [role=link], [tabindex]:not([tabindex='-1'])")) {
      const r = el.getBoundingClientRect(), s = getComputedStyle(el);
      if (!r.width || !r.height || s.visibility === "hidden") continue;
      // Inline links inside a sentence are exempt, as WCAG 2.5.8 exempts them.
      if (el.tagName === "A" && s.display === "inline" && el.parentElement && el.parentElement.textContent.trim().length > el.textContent.trim().length + 20) continue;
      if (r.width < 44 || r.height < 44) out.smallTargets.push({ el: path(el), label: label(el), ...where(el) });
    }
    for (const el of document.querySelectorAll("input:not([type=hidden]):not([type=checkbox]):not([type=radio]), select, textarea")) {
      const size = parseFloat(getComputedStyle(el).fontSize);
      if (size < 16) out.smallInputs.push({ el: path(el), label: label(el), fontSize: size });
    }
    // Rules that change something on hover with no (hover: hover) guard stick after a tap.
    for (const sheet of document.styleSheets) {
      let rules; try { rules = sheet.cssRules; } catch { continue; }
      const walk = (list, guarded) => { for (const r of list) { if (r.selectorText) { if (!guarded && r.selectorText.includes(":hover")) out.hoverOnly++; } else if (r.media) walk(r.cssRules, guarded || /hover:\s*hover|pointer:\s*fine/.test(r.media.mediaText)); else if (r.cssRules) walk(r.cssRules, guarded); } };
      walk(rules, false);
    }
  }
  for (const el of document.querySelectorAll("body *")) {
    const s = getComputedStyle(el);
    if (s.position !== "fixed" && s.position !== "sticky") continue;
    const r = el.getBoundingClientRect();
    if (r.height * r.width > innerWidth * innerHeight * 0.25) out.fixedCover.push({ el: path(el), share: Math.round((r.height * r.width * 100) / (innerWidth * innerHeight)) });
  }
  for (const img of document.querySelectorAll("img")) if (!img.getAttribute("width") && !img.getAttribute("height") && !getComputedStyle(img).aspectRatio.includes("/")) out.unsizedImages.push(img.currentSrc || img.src);
  out.unsizedImages = out.unsizedImages.slice(0, 10);
  return out;
};

// Collect layout shifts and paint timings from the first byte.
const observe = `
  window.__qa = { cls: 0, shifts: [], fcp: null, lcp: null };
  new PerformanceObserver((l) => { for (const e of l.getEntries()) if (!e.hadRecentInput) { __qa.cls += e.value; if (e.value > 0.02) __qa.shifts.push({ at: Math.round(e.startTime), value: +e.value.toFixed(3), from: (e.sources || []).map((s) => s.node && s.node.nodeName).filter(Boolean) }); } }).observe({ type: "layout-shift", buffered: true });
  new PerformanceObserver((l) => { for (const e of l.getEntries()) if (e.name === "first-contentful-paint") __qa.fcp = Math.round(e.startTime); }).observe({ type: "paint", buffered: true });
  new PerformanceObserver((l) => { const e = l.getEntries().at(-1); if (e) __qa.lcp = Math.round(e.startTime); }).observe({ type: "largest-contentful-paint", buffered: true });
`;

const slug = (p) => p.replace(/[^a-z0-9]+/gi, "_").replace(/^_|_$/g, "") || "index";
const shot = (page, file) => (args.selector ? page.locator(args.selector).first().screenshot({ path: file, animations: "disabled", caret: "hide" }) : page.screenshot({ path: file, fullPage: true, animations: "disabled", caret: "hide" }));

async function visit(browser, path, width, throttle) {
  const { touch, options } = profile(width);
  const context = await browser.newContext(options);
  await context.addInitScript(observe);
  const page = await context.newPage();
  const errors = [], failed = [];
  let bytes = 0, requests = 0;
  page.on("console", (m) => m.type() === "error" && errors.push(m.text().slice(0, 200)));
  page.on("pageerror", (e) => errors.push(String(e).slice(0, 200)));
  page.on("requestfailed", (r) => failed.push(`${r.failure()?.errorText} ${r.url()}`.slice(0, 200)));
  page.on("response", async (r) => { requests++; const n = Number(r.headers()["content-length"]); if (n) bytes += n; else bytes += (await r.body().catch(() => Buffer.alloc(0))).length; });
  const base = `${slug(path)}-${width}-${label}`;
  const row = { path, width, touch, network: throttle ? network : "fast", errors, failed };
  if (throttle) {
    const cdp = await context.newCDPSession(page);
    await cdp.send("Network.enable");
    await cdp.send("Network.setCacheDisabled", { cacheDisabled: true });
    await cdp.send("Network.emulateNetworkConditions", { offline: false, ...networks[network] });
    if (cpu > 1) await cdp.send("Emulation.setCPUThrottlingRate", { rate: cpu });
    const started = Date.now();
    const nav = page.goto(new URL(path, args.base).href, { waitUntil: "load", timeout: 120_000 }).then(() => (row.loadMs = Date.now() - started), (e) => (row.loadError = String(e).slice(0, 200)));
    row.filmstrip = [];
    for (const at of filmstrip) {
      if (row.loadMs !== undefined && at > row.loadMs + 1000) break;
      await page.waitForTimeout(Math.max(0, at - (Date.now() - started)));
      const file = `${base}-3g-${at}.png`;
      await page.screenshot({ path: join(args.out, file), animations: "disabled", caret: "hide" }).catch(() => {});
      row.filmstrip.push(file);
    }
    await nav;
  } else {
    await page.goto(new URL(path, args.base).href, { waitUntil: "networkidle", timeout: 60_000 }).catch((e) => (row.loadError = String(e).slice(0, 200)));
    if (steps) await steps(page, { width, touch });
    await page.evaluate(() => document.fonts.ready);
    row.screenshot = `${base}.png`;
    await shot(page, join(args.out, row.screenshot));
    row.checks = await page.evaluate(inspect, touch);
  }
  await page.waitForTimeout(500);
  Object.assign(row, await page.evaluate(() => ({ fcp: __qa.fcp, lcp: __qa.lcp, cls: +__qa.cls.toFixed(3), shifts: __qa.shifts.slice(0, 5) })).catch(() => ({})));
  row.requests = requests;
  row.kb = Math.round(bytes / 1024);
  await context.close();
  return row;
}

const browser = await pw[browserName].launch();
const report = [];
for (const path of paths) {
  for (const width of widths) {
    const fast = await visit(browser, path, width, false);
    report.push(fast);
    const c = fast.checks ?? {};
    const flags = [c.overflowX && `scrolls sideways (${c.overflowX.scrollWidth}px)`, c.smallTargets?.length && `${c.smallTargets.length} small tap targets`, c.smallInputs?.length && `${c.smallInputs.length} inputs under 16px`, c.fixedCover?.length && "fixed element covers a quarter of the screen", fast.cls > 0.1 && `CLS ${fast.cls}`, fast.errors.length && `${fast.errors.length} console errors`, fast.failed.length && `${fast.failed.length} failed requests`].filter(Boolean);
    console.log(`${String(width).padStart(4)} ${path} ${flags.length ? flags.join(", ") : "nothing flagged"}`);
  }
  // One throttled load per path at the narrowest phone width and one desktop width is what a 3G
  // visitor meets; every width under 3G only repeats the same waterfall.
  if (network !== "none" && browserName === "chromium" && !args.steps) {
    for (const width of [Math.min(...widths), Math.max(...widths)]) {
      const slow = await visit(browser, path, width, true);
      report.push(slow);
      console.log(`${String(width).padStart(4)} ${path} ${network}: FCP ${slow.fcp ?? "?"}ms, LCP ${slow.lcp ?? "?"}ms, load ${slow.loadMs ?? slow.loadError}, ${slow.requests} requests, ${slow.kb} KB, CLS ${slow.cls}`);
    }
  }
}
await browser.close();
writeFileSync(join(args.out, "report.json"), JSON.stringify(report, null, 2));
console.log(`\nReport: ${join(args.out, "report.json")}`);
