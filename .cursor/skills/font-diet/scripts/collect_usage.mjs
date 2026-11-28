#!/usr/bin/env node
// Record what each page needs from its web fonts, and what it downloads.
//
// node collect_usage.mjs --base http://localhost:3000 --paths paths.txt --out font-usage [--viewports 390x844,1280x800] [--manifest public/fonts/manifest.json]
//
// For every page and viewport it walks every text node (including open shadow roots, ::before/::after
// content, placeholders, and input values) and records, per web font family and style: the characters
// after text-transform, the computed weights, sizes (for opsz), stretch, font-variation-settings,
// font-feature-settings and font-variant-* values, and side effects that draw extra glyphs
// (hyphens: auto, text-overflow: ellipsis, <q> quotes). It asks Chrome which platform font drew each
// node, so text that falls back to a system font today (CJK, emoji) is visible. It also records every
// font request with its transfer size and what the page preloads.
//
// Hover, focus, open menus, and text that appears after interaction are not seen. Grep the styles for those.
// With --manifest (from subset_fonts.py) it checks that each page loads an extended file only when the
// page has a character in that file's unicode-range.
import { createRequire } from "node:module";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

// Resolve playwright from the script's repo, or else from the directory you run it in.
const { chromium } = await import("playwright").catch(() => createRequire(join(process.cwd(), "noop.js"))("playwright"));

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, all) => (a.startsWith("--") ? [...acc, [a.slice(2), all[i + 1]]] : acc), []),
);
if (!args.base || !args.paths || !args.out) {
  console.error("usage: collect_usage.mjs --base URL --paths paths.txt --out DIR [--viewports 390x844,1280x800] [--manifest manifest.json]");
  process.exit(2);
}
const paths = readFileSync(args.paths, "utf8").split("\n").map((s) => s.trim()).filter((s) => s && !s.startsWith("#"));
const viewports = (args.viewports ?? "390x844,1280x800").split(",").map((v) => {
  const [width, height] = v.split("x").map(Number);
  return { width, height };
});
mkdirSync(args.out, { recursive: true });

function collect() {
  const webFamilies = new Set([...document.fonts].map((f) => f.family.replace(/^["']|["']$/g, "")));
  const pick = (stack) => {
    for (const raw of stack.split(",")) {
      const name = raw.trim().replace(/^["']|["']$/g, "");
      if (webFamilies.has(name)) return name;
    }
    return null;
  };
  const out = {};
  const marks = [];
  const bucket = (cs) => {
    const fam = pick(cs.fontFamily);
    if (!fam) return null;
    const key = `${fam}|${cs.fontStyle.startsWith("oblique") ? "oblique" : cs.fontStyle}`;
    return (out[key] ??= {
      family: fam, style: cs.fontStyle, chars: new Set(), weights: new Set(), sizes: new Set(), stretch: new Set(),
      variationSettings: new Set(), featureSettings: new Set(), variants: new Set(), opticalSizingNone: false,
      sideEffects: new Set(), synthesis: new Set(), nodes: 0,
    });
  };
  const transform = (text, cs, lang) => {
    const t = cs.textTransform;
    if (t.includes("uppercase")) return text.toLocaleUpperCase(lang || undefined);
    if (t.includes("lowercase")) return text.toLocaleLowerCase(lang || undefined);
    if (t.includes("capitalize")) return text + text.toLocaleUpperCase(lang || undefined);
    return text;
  };
  const record = (b, text, cs, el) => {
    for (const ch of transform(text, cs, el.closest("[lang]")?.getAttribute("lang"))) {
      if (ch.codePointAt(0) >= 0x20) b.chars.add(ch);
    }
    b.weights.add(cs.fontWeight);
    b.sizes.add(parseFloat(cs.fontSize));
    b.stretch.add(cs.fontStretch);
    if (cs.fontVariationSettings !== "normal") b.variationSettings.add(cs.fontVariationSettings);
    if (cs.fontFeatureSettings !== "normal") b.featureSettings.add(cs.fontFeatureSettings);
    for (const p of ["fontVariantLigatures", "fontVariantCaps", "fontVariantNumeric", "fontVariantEastAsian", "fontVariantPosition", "fontVariantAlternates", "fontKerning"]) {
      if (cs[p] && cs[p] !== "normal" && cs[p] !== "auto") b.variants.add(`${p}: ${cs[p]}`);
    }
    if (cs.fontOpticalSizing === "none") b.opticalSizingNone = true;
    if (cs.fontSynthesis && cs.fontSynthesis !== "weight style small-caps") b.synthesis.add(cs.fontSynthesis);
    if (cs.hyphens === "auto") { b.sideEffects.add("hyphens: auto"); b.chars.add("‐"); b.chars.add("-"); }
    if (cs.textOverflow === "ellipsis") { b.sideEffects.add("text-overflow: ellipsis"); b.chars.add("…"); }
    b.nodes++;
  };
  const contentText = (value, el) => {
    if (!value || value === "none" || value === "normal") return "";
    let s = "";
    for (const m of value.matchAll(/"((?:[^"\\]|\\.)*)"|attr\(([^)]+)\)|(open-quote|close-quote)|counter\(/g)) {
      if (m[1] !== undefined) s += m[1].replace(/\\([0-9a-fA-F]{1,6})\s?/g, (_, h) => String.fromCodePoint(parseInt(h, 16))).replace(/\\(.)/g, "$1");
      else if (m[2]) s += el.getAttribute(m[2].trim()) ?? "";
      else if (m[3]) s += "“”‘’\"'";
      else s += "0123456789.";
    }
    return s;
  };
  const visit = (root) => {
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
    for (let n = walker.currentNode; n; n = walker.nextNode()) {
      if (n.nodeType === Node.ELEMENT_NODE) {
        const el = n;
        if (["SCRIPT", "STYLE", "NOSCRIPT", "TEMPLATE", "HEAD", "TITLE"].includes(el.tagName)) continue;
        if (el.shadowRoot) visit(el.shadowRoot);
        for (const pseudo of ["::before", "::after", "::marker"]) {
          const pcs = getComputedStyle(el, pseudo);
          const text = contentText(pcs.content, el);
          if (text) { const b = bucket(pcs); if (b) record(b, text, pcs, el); }
        }
        if (el.tagName === "Q") { const b = bucket(getComputedStyle(el)); if (b) record(b, "“”‘’", getComputedStyle(el), el); }
        if (el.tagName === "INPUT" || el.tagName === "TEXTAREA") {
          const text = (el.value ?? "") + (el.placeholder ?? "");
          if (text) { const cs = getComputedStyle(el); const b = bucket(cs); if (b) record(b, text, cs, el); }
        }
        continue;
      }
      const text = n.nodeValue;
      if (!text || !text.trim()) continue;
      const el = n.parentElement;
      if (!el || ["SCRIPT", "STYLE", "NOSCRIPT", "TEMPLATE", "TITLE"].includes(el.tagName)) continue;
      const cs = getComputedStyle(el);
      const b = bucket(cs);
      if (!b) continue;
      record(b, text, cs, el);
      if (marks.length < 3000 && !el.hasAttribute("data-font-usage")) {
        el.setAttribute("data-font-usage", `${marks.length}`);
        marks.push(`${b.family}|${b.style.startsWith("oblique") ? "oblique" : b.style}`);
      }
    }
  };
  visit(document.documentElement);
  const families = {};
  for (const [k, b] of Object.entries(out)) {
    families[k] = {
      family: b.family, style: b.style, nodes: b.nodes,
      chars: [...b.chars].sort().join(""), weights: [...b.weights].map(Number).sort((x, y) => x - y),
      sizes: [...b.sizes].sort((x, y) => x - y), stretch: [...b.stretch], variationSettings: [...b.variationSettings],
      featureSettings: [...b.featureSettings], variants: [...b.variants], opticalSizingNone: b.opticalSizingNone,
      synthesis: [...b.synthesis], sideEffects: [...b.sideEffects],
    };
  }
  const preloads = [...document.querySelectorAll('link[rel~="preload"][as="font"]')].map((l) => l.href);
  const faces = [...document.fonts].map((f) => ({ family: f.family, style: f.style, weight: f.weight, unicodeRange: f.unicodeRange, status: f.status }));
  return { families, preloads, faces, marks };
}

function parseRange(s) {
  const set = [];
  for (const part of s.split(",")) {
    const p = part.trim().toUpperCase().replace(/^U\+/, "");
    if (!p) continue;
    const [lo, hi] = p.includes("-") ? p.split("-") : [p.replace(/\?/g, "0"), p.replace(/\?/g, "F")];
    set.push([parseInt(lo, 16), parseInt(hi, 16)]);
  }
  return (cp) => set.some(([lo, hi]) => cp >= lo && cp <= hi);
}

const manifest = args.manifest ? JSON.parse(readFileSync(args.manifest, "utf8")) : null;
const browser = await chromium.launch();
const pages = [];
for (const vp of viewports) {
  for (const path of paths) {
    const context = await browser.newContext({ viewport: vp, deviceScaleFactor: 1 });
    const page = await context.newPage();
    const requests = [];
    page.on("requestfinished", async (req) => {
      const type = req.resourceType();
      const url = req.url();
      if (type !== "font" && !/\.(woff2?|ttf|otf)(\?|$)/i.test(url)) return;
      const sizes = await req.sizes().catch(() => null);
      const res = await req.response();
      requests.push({ url, status: res?.status(), bytes: sizes ? sizes.responseBodySize + sizes.responseHeadersSize : null, body: sizes?.responseBodySize ?? null });
    });
    await page.goto(new URL(path, args.base).href, { waitUntil: "networkidle" });
    await page.evaluate(() => document.fonts.ready);
    await page.waitForTimeout(300);
    const data = await page.evaluate(collect);
    const cdp = await context.newCDPSession(page);
    await cdp.send("DOM.enable");
    await cdp.send("CSS.enable");
    const { root } = await cdp.send("DOM.getDocument", { depth: -1, pierce: true });
    const { nodeIds } = await cdp.send("DOM.querySelectorAll", { nodeId: root.nodeId, selector: "[data-font-usage]" });
    const platform = {};
    for (const nodeId of nodeIds) {
      const attrs = (await cdp.send("DOM.getAttributes", { nodeId })).attributes;
      const key = data.marks[Number(attrs[attrs.indexOf("data-font-usage") + 1])];
      const { fonts } = await cdp.send("CSS.getPlatformFontsForNode", { nodeId }).catch(() => ({ fonts: [] }));
      for (const f of fonts) {
        const name = `${f.familyName}${f.isCustomFont ? " (web font)" : " (system)"}`;
        platform[key] ??= {};
        platform[key][name] = (platform[key][name] ?? 0) + f.glyphCount;
      }
    }
    for (const [k, v] of Object.entries(platform)) if (data.families[k]) data.families[k].platformFonts = v;
    await page.waitForTimeout(200);
    const entry = { path, viewport: `${vp.width}x${vp.height}`, fontBytes: requests.reduce((s, r) => s + (r.bytes ?? 0), 0), fontRequests: requests, preloads: data.preloads, faces: data.faces, families: data.families };
    if (manifest) {
      entry.extendedCheck = [];
      for (const font of manifest.fonts) {
        const ext = font.files.find((f) => f.part === "ext");
        if (!ext) continue;
        const inRange = parseRange(ext.unicode_range);
        const needed = Object.values(data.families).filter((f) => f.family === font.family && (f.style === font.style || (f.style.startsWith("oblique") && font.style.startsWith("oblique")))).flatMap((f) => [...f.chars]).filter((c) => inRange(c.codePointAt(0)));
        const loaded = requests.some((r) => r.url.includes(ext.file));
        entry.extendedCheck.push({ file: ext.file, loaded, triggeredBy: [...new Set(needed)].join("") });
      }
    }
    const urls = requests.map((r) => r.url);
    entry.duplicateRequests = [...new Set(urls.filter((u, i) => urls.indexOf(u) !== i))];
    entry.unusedPreloads = data.preloads.filter((u) => !urls.includes(u));
    pages.push(entry);
    const warn = [
      ...entry.duplicateRequests.map((u) => `fetched twice (preload and font-face differ, often crossorigin): ${u}`),
      ...entry.unusedPreloads.map((u) => `preloaded but not requested as a font: ${u}`),
    ];
    console.log(`${entry.viewport} ${path}: ${requests.length} font requests, ${entry.fontBytes.toLocaleString()} B, preloads ${data.preloads.length}${warn.map((w) => `\n  ${w}`).join("")}`);
    await context.close();
  }
}
await browser.close();

const byFamily = {};
for (const p of pages) {
  for (const [k, f] of Object.entries(p.families)) {
    const agg = (byFamily[k] ??= { chars: new Map(), weights: new Set(), sizes: new Set(), variationSettings: new Set(), featureSettings: new Set(), variants: new Set(), sideEffects: new Set(), platformFonts: {}, pages: new Set() });
    agg.pages.add(p.path);
    for (const ch of f.chars) { if (!agg.chars.has(ch)) agg.chars.set(ch, new Set()); agg.chars.get(ch).add(p.path); }
    f.weights.forEach((w) => agg.weights.add(w));
    f.sizes.forEach((s) => agg.sizes.add(s));
    for (const key of ["variationSettings", "featureSettings", "variants", "sideEffects"]) f[key].forEach((v) => agg[key].add(v));
    for (const [n, g] of Object.entries(f.platformFonts ?? {})) agg.platformFonts[n] = (agg.platformFonts[n] ?? 0) + g;
  }
}
const summary = {};
for (const [k, a] of Object.entries(byFamily)) {
  const all = [...a.chars.keys()].sort();
  const nonAscii = all.filter((c) => c.codePointAt(0) > 0x7e).map((c) => ({ char: c, code: "U+" + c.codePointAt(0).toString(16).toUpperCase().padStart(4, "0"), pages: a.chars.get(c).size }));
  nonAscii.sort((x, y) => y.pages - x.pages);
  summary[k] = {
    pages: a.pages.size, chars: all.join(""), weights: [...a.weights].sort((x, y) => x - y), sizes: [...a.sizes].sort((x, y) => x - y),
    variationSettings: [...a.variationSettings], featureSettings: [...a.featureSettings], variants: [...a.variants], sideEffects: [...a.sideEffects],
    platformFonts: a.platformFonts, nonAsciiByPages: nonAscii,
  };
  writeFileSync(join(args.out, `${k.replace(/[^a-z0-9]+/gi, "-").toLowerCase()}.txt`), all.join(""));
}
writeFileSync(join(args.out, "usage.json"), JSON.stringify({ base: args.base, pages, summary }, null, 2));
console.log("\nper family (all pages, all viewports):");
for (const [k, s] of Object.entries(summary)) {
  console.log(`  ${k}: ${s.chars.length} chars, weights ${s.weights.join(" ")}, sizes ${s.sizes[0]}-${s.sizes.at(-1)}px`);
  if (s.variationSettings.length) console.log(`    font-variation-settings: ${s.variationSettings.join(" | ")}`);
  if (s.featureSettings.length) console.log(`    font-feature-settings: ${s.featureSettings.join(" | ")}`);
  if (s.variants.length) console.log(`    ${s.variants.join(" | ")}`);
  if (s.sideEffects.length) console.log(`    side effects: ${s.sideEffects.join(", ")}`);
  console.log(`    drawn by: ${Object.entries(s.platformFonts).map(([n, g]) => `${n} ${g}`).join(", ")}`);
  const common = s.nonAsciiByPages.filter((c) => c.pages * 2 >= s.pages);
  if (common.length) console.log(`    non-ASCII on half the pages or more: ${common.map((c) => `${c.char} ${c.code} (${c.pages})`).join(", ")}`);
}
if (manifest) {
  const bad = pages.flatMap((p) => (p.extendedCheck ?? []).filter((c) => c.loaded !== Boolean(c.triggeredBy)).map((c) => `${p.viewport} ${p.path}: ${c.file} loaded=${c.loaded} needed by "${c.triggeredBy}"`));
  console.log(bad.length ? `\nextended file loads that do not match the page's characters:\n  ${bad.join("\n  ")}` : "\nextended files load only on pages that need them");
}
