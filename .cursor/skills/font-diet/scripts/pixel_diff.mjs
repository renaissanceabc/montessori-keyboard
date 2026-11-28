#!/usr/bin/env node
// Screenshot the same pages from a before build and an after build, and diff them pixel by pixel.
//
// node pixel_diff.mjs --before http://localhost:4001 --after http://localhost:4002 --paths paths.txt --out font-diff \
//   [--viewports 390x844,1280x800] [--dpr 1,2] [--wait-extended]
//
// Both sides get the same viewport, scale, frozen clock, seeded Math.random, and no animations or caret.
// Each screenshot waits for network idle and document.fonts.ready, so it shows the final fonts, not a
// fallback mid-swap. Writes before/after/diff PNGs for every page that differs, plus crops of the
// largest differing regions, and report.json. Exits 1 when any page differs.
import { createRequire } from "node:module";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

// Resolve playwright from the script's repo, or else from the directory you run it in.
const { chromium } = await import("playwright").catch(() => createRequire(join(process.cwd(), "noop.js"))("playwright"));

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, all) => (a.startsWith("--") ? [...acc, [a.slice(2), all[i + 1]?.startsWith("--") ? "1" : all[i + 1]]] : acc), []),
);
if (!args.before || !args.after || !args.paths || !args.out) {
  console.error("usage: pixel_diff.mjs --before URL --after URL --paths paths.txt --out DIR [--viewports WxH,...] [--dpr 1,2]");
  process.exit(2);
}
const paths = readFileSync(args.paths, "utf8").split("\n").map((s) => s.trim()).filter((s) => s && !s.startsWith("#"));
const viewports = (args.viewports ?? "390x844,1280x800").split(",").map((v) => v.split("x").map(Number));
const dprs = (args.dpr ?? "1,2").split(",").map(Number);
mkdirSync(args.out, { recursive: true });

const freeze = `
  (() => {
    let seed = 42;
    Math.random = () => ((seed = (seed * 16807) % 2147483647) - 1) / 2147483646;
    const css = '*,*::before,*::after{animation:none!important;transition:none!important;caret-color:transparent!important;scroll-behavior:auto!important}';
    const add = () => { const s = document.createElement('style'); s.textContent = css; document.head.appendChild(s); };
    if (document.head) add(); else document.addEventListener('DOMContentLoaded', add);
  })();
`;

async function shoot(browser, base, path, [width, height], dpr) {
  const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: dpr, reducedMotion: "reduce" });
  await context.addInitScript(freeze);
  const page = await context.newPage();
  await page.clock.install({ time: new Date("2026-01-01T12:00:00Z") });
  await page.goto(new URL(path, base).href, { waitUntil: "networkidle" });
  await page.evaluate(async () => {
    for (let y = 0; y < document.body.scrollHeight; y += window.innerHeight) { window.scrollTo(0, y); await new Promise((r) => setTimeout(r, 50)); }
    window.scrollTo(0, 0);
    await document.fonts.ready;
  });
  await page.waitForLoadState("networkidle");
  await page.evaluate(() => document.fonts.ready);
  const faces = await page.evaluate(() => [...document.fonts].map((f) => `${f.family} ${f.style} ${f.weight} ${f.status}`));
  const png = await page.screenshot({ fullPage: true, animations: "disabled", caret: "hide" });
  await context.close();
  return { png, faces };
}

async function diff(page, a, b) {
  return page.evaluate(async ([a64, b64]) => {
    const load = (src) => new Promise((res) => { const i = new Image(); i.onload = () => res(i); i.src = "data:image/png;base64," + src; });
    const [ia, ib] = await Promise.all([load(a64), load(b64)]);
    const w = Math.max(ia.width, ib.width), h = Math.max(ia.height, ib.height);
    const read = (img) => { const c = new OffscreenCanvas(w, h); const x = c.getContext("2d"); x.fillStyle = "#ff00ff"; x.fillRect(0, 0, w, h); x.drawImage(img, 0, 0); return x.getImageData(0, 0, w, h).data; };
    const da = read(ia), db = read(ib);
    const out = new OffscreenCanvas(w, h), ox = out.getContext("2d"), od = ox.createImageData(w, h);
    let changed = 0, maxDelta = 0;
    const cell = 24, cols = Math.ceil(w / cell), cells = new Map();
    for (let i = 0; i < da.length; i += 4) {
      const d = Math.max(Math.abs(da[i] - db[i]), Math.abs(da[i + 1] - db[i + 1]), Math.abs(da[i + 2] - db[i + 2]), Math.abs(da[i + 3] - db[i + 3]));
      const g = (da[i] + da[i + 1] + da[i + 2]) / 3;
      if (d > 0) {
        changed++; maxDelta = Math.max(maxDelta, d);
        od.data[i] = 255; od.data[i + 1] = 0; od.data[i + 2] = 0; od.data[i + 3] = 255;
        const p = i / 4, k = Math.floor((p % w) / cell) + cols * Math.floor(p / w / cell);
        const c = cells.get(k) ?? { n: 0, max: 0 }; c.n++; c.max = Math.max(c.max, d); cells.set(k, c);
      } else { od.data[i] = od.data[i + 1] = od.data[i + 2] = 255 - (255 - g) * 0.15; od.data[i + 3] = 255; }
    }
    ox.putImageData(od, 0, 0);
    const toB64 = async (canvas) => { const blob = await canvas.convertToBlob({ type: "image/png" }); const buf = new Uint8Array(await blob.arrayBuffer()); let s = ""; for (const x of buf) s += String.fromCharCode(x); return btoa(s); };
    // Merge touching cells into regions, largest first.
    const seen = new Set(), regions = [];
    for (const k of cells.keys()) {
      if (seen.has(k)) continue;
      const stack = [k]; seen.add(k);
      let x0 = Infinity, y0 = Infinity, x1 = -1, y1 = -1, n = 0, max = 0;
      while (stack.length) {
        const c = stack.pop(), cx = c % cols, cy = Math.floor(c / cols), v = cells.get(c);
        n += v.n; max = Math.max(max, v.max);
        x0 = Math.min(x0, cx); y0 = Math.min(y0, cy); x1 = Math.max(x1, cx); y1 = Math.max(y1, cy);
        for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1], [1, -1], [-1, 1]]) {
          const nk = cx + dx + cols * (cy + dy);
          if (cx + dx >= 0 && cx + dx < cols && cells.has(nk) && !seen.has(nk)) { seen.add(nk); stack.push(nk); }
        }
      }
      regions.push({ x: x0 * cell, y: y0 * cell, w: (x1 - x0 + 1) * cell, h: (y1 - y0 + 1) * cell, pixels: n, maxDelta: max });
    }
    regions.sort((r, s) => s.pixels - r.pixels);
    const crops = [];
    for (const r of regions.slice(0, 6)) {
      const pad = 16, x = Math.max(0, r.x - pad), y = Math.max(0, r.y - pad), cw = Math.min(w - x, r.w + 2 * pad), ch = Math.min(h - y, r.h + 2 * pad);
      const scale = Math.max(1, Math.min(4, Math.floor(600 / cw)));
      const c = new OffscreenCanvas(cw * scale * 3 + 8, ch * scale), cx = c.getContext("2d");
      cx.imageSmoothingEnabled = false; cx.fillStyle = "#888"; cx.fillRect(0, 0, c.width, c.height);
      [ia, ib, out].forEach((src, j) => cx.drawImage(src, x, y, cw, ch, j * (cw * scale + 4), 0, cw * scale, ch * scale));
      crops.push(await toB64(c));
    }
    return { width: w, height: h, sizeA: [ia.width, ia.height], sizeB: [ib.width, ib.height], changed, maxDelta, regions: regions.slice(0, 20), diff: changed ? await toB64(out) : null, crops };
  }, [a.toString("base64"), b.toString("base64")]);
}

const browser = await chromium.launch();
const scratch = await (await browser.newContext()).newPage();
const report = [];
for (const vp of viewports) {
  for (const dpr of dprs) {
    for (const path of paths) {
      const before = await shoot(browser, args.before, path, vp, dpr);
      const after = await shoot(browser, args.after, path, vp, dpr);
      const d = await diff(scratch, before.png, after.png);
      const slug = `${path.replace(/[^a-z0-9]+/gi, "_").replace(/^_|_$/g, "") || "index"}-${vp[0]}x${vp[1]}@${dpr}x`;
      const row = { path, viewport: `${vp[0]}x${vp[1]}`, dpr, changedPixels: d.changed, maxChannelDelta: d.maxDelta, sizeBefore: d.sizeA, sizeAfter: d.sizeB, regions: d.regions, facesBefore: before.faces, facesAfter: after.faces };
      if (d.changed) {
        writeFileSync(join(args.out, `${slug}.before.png`), before.png);
        writeFileSync(join(args.out, `${slug}.after.png`), after.png);
        writeFileSync(join(args.out, `${slug}.diff.png`), Buffer.from(d.diff, "base64"));
        d.crops.forEach((c, i) => writeFileSync(join(args.out, `${slug}.region${i + 1}.png`), Buffer.from(c, "base64")));
        row.files = { before: `${slug}.before.png`, after: `${slug}.after.png`, diff: `${slug}.diff.png`, crops: d.crops.map((_, i) => `${slug}.region${i + 1}.png`) };
      }
      report.push(row);
      const size = d.sizeA.join("x") === d.sizeB.join("x") ? "" : ` SIZE ${d.sizeA.join("x")} -> ${d.sizeB.join("x")}`;
      console.log(`${d.changed ? "DIFF" : "same"} ${row.viewport}@${dpr}x ${path}${d.changed ? `: ${d.changed} px in ${d.regions.length} regions, max channel delta ${d.maxDelta}` : ""}${size}`);
    }
  }
}
await browser.close();
writeFileSync(join(args.out, "report.json"), JSON.stringify(report, null, 2));
const n = report.filter((r) => r.changedPixels).length;
console.log(`\n${report.length - n} of ${report.length} screenshots identical. Report: ${join(args.out, "report.json")}`);
process.exit(n ? 1 : 0);
