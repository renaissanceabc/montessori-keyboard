#!/usr/bin/env node
// Load-test analysis for the load-test skill. No dependencies. Runs on Node 18+ or Bun.
//
//   node analyze.mjs results.jsonl [more.jsonl ...] --out loadtest/report [--budget-ms 200] [--metric ms] [--alpha 0.05] [--boot 2000] [--seed 1]
//
// Input: JSON Lines (or one JSON array), one object per timed sample:
//   {"query":"lifemap.list","variant":"whale","scale":100,"phase":"before","ms":12.4,"ok":true}
// query    name of the real query or procedure (required)
// variant  optional: tenant shape, concurrency, page depth; becomes part of the series name
// scale    data multiplier, such as 1, 10, 100, 1000 (required)
// phase    "before" or "after" (default "before")
// ms       wall time in milliseconds (required; for a timeout, the timeout)
// ok       false for an error or timeout (default true). A failed sample ranks as slower than any success.
// --metric analyzes another numeric field instead of ms, such as docsRead or bytesRead. --budget-ms is then in that unit.
//
// Writes summary.json, report.md and chart.svg into --out, and prints report.md.

import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const args = process.argv.slice(2);
const opts = { out: "loadtest/report", budgetMs: 200, metric: "ms", alpha: 0.05, boot: 2000, seed: 1 };
const inputs = [];
for (let i = 0; i < args.length; i++) {
  const a = args[i];
  const next = () => {
    const v = args[++i];
    if (v === undefined) fail(`${a} needs a value`);
    return v;
  };
  if (a === "--out") opts.out = next();
  else if (a === "--budget-ms") opts.budgetMs = Number(next());
  else if (a === "--metric") opts.metric = next();
  else if (a === "--alpha") opts.alpha = Number(next());
  else if (a === "--boot") opts.boot = Number(next());
  else if (a === "--seed") opts.seed = Number(next());
  else if (a === "-h" || a === "--help") {
    console.log(readFileSync(new URL(import.meta.url), "utf8").split("\n").slice(1, 15).join("\n"));
    process.exit(0);
  } else if (a.startsWith("--")) fail(`unknown option ${a}`);
  else inputs.push(a);
}
if (inputs.length === 0) fail("give at least one results file");

function fail(message) {
  console.error(`analyze: ${message}`);
  process.exit(2);
}

// ---------- load ----------

const samples = [];
for (const file of inputs) {
  const raw = readFileSync(file, "utf8").trim();
  if (!raw) continue;
  const rows = raw.startsWith("[") ? JSON.parse(raw) : raw.split("\n").filter((l) => l.trim()).map((l, n) => {
    try {
      return JSON.parse(l);
    } catch {
      fail(`${file}:${n + 1} is not JSON`);
    }
  });
  for (const r of rows) {
    if (typeof r.query !== "string" || !Number.isFinite(r.scale) || !Number.isFinite(r[opts.metric])) {
      fail(`bad sample in ${file}: ${JSON.stringify(r)}`);
    }
    const phase = r.phase ?? "before";
    if (phase !== "before" && phase !== "after") fail(`phase must be before or after: ${JSON.stringify(r)}`);
    samples.push({ series: r.variant ? `${r.query} [${r.variant}]` : r.query, scale: r.scale, phase, ms: r[opts.metric], ok: r.ok !== false });
  }
}
if (samples.length === 0) fail("no samples");

// ---------- stats ----------

function rng(seed) {
  let t = seed >>> 0;
  return () => {
    t = (t + 0x6d2b79f5) >>> 0;
    let x = Math.imul(t ^ (t >>> 15), 1 | t);
    x = (x + Math.imul(x ^ (x >>> 7), 61 | x)) ^ x;
    return ((x ^ (x >>> 14)) >>> 0) / 4294967296;
  };
}
const random = rng(opts.seed);

function quantile(sorted, q) {
  if (sorted.length === 0) return NaN;
  const pos = (sorted.length - 1) * q;
  const lo = Math.floor(pos);
  const hi = Math.ceil(pos);
  if (lo === hi) return sorted[lo];
  if (!Number.isFinite(sorted[hi])) return sorted[hi];
  return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo);
}
const median = (sorted) => quantile(sorted, 0.5);

function bootMedians(sorted, b) {
  const n = sorted.length;
  const out = new Float64Array(b);
  const buf = new Float64Array(n);
  for (let i = 0; i < b; i++) {
    for (let j = 0; j < n; j++) buf[j] = sorted[Math.floor(random() * n)];
    buf.sort();
    out[i] = median(buf);
  }
  return out;
}

function ci(values) {
  const s = Float64Array.from(values).sort();
  return [quantile(s, 0.025), quantile(s, 0.975)];
}

function cmp(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

function erf(x) {
  const s = Math.sign(x);
  const ax = Math.abs(x);
  const t = 1 / (1 + 0.3275911 * ax);
  const y = 1 - ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * Math.exp(-ax * ax);
  return s * y;
}
const phi = (z) => 0.5 * (1 + erf(z / Math.SQRT2));

// Two-sided Mann-Whitney U with tie correction and continuity correction.
// Returns p and the probability that a random "after" sample is faster than a random "before" one.
function mannWhitney(before, after) {
  const all = [...before.map((v) => [v, 0]), ...after.map((v) => [v, 1])].sort((p, q) => cmp(p[0], q[0]));
  const n1 = before.length;
  const n2 = after.length;
  const n = n1 + n2;
  let rankAfter = 0;
  let tieTerm = 0;
  for (let i = 0; i < n; ) {
    let j = i;
    while (j + 1 < n && all[j + 1][0] === all[i][0]) j++;
    const avg = (i + j + 2) / 2;
    const t = j - i + 1;
    tieTerm += t * t * t - t;
    for (let k = i; k <= j; k++) if (all[k][1] === 1) rankAfter += avg;
    i = j + 1;
  }
  const uAfter = rankAfter - (n2 * (n2 + 1)) / 2;
  const mu = (n1 * n2) / 2;
  const sigma = Math.sqrt(((n1 * n2) / 12) * (n + 1 - tieTerm / (n * (n - 1))));
  const pAfterFaster = 1 - uAfter / (n1 * n2);
  if (sigma === 0) return { p: 1, pAfterFaster };
  const z = (Math.abs(uAfter - mu) - 0.5) / sigma;
  return { p: Math.min(1, 2 * (1 - phi(Math.max(0, z)))), pAfterFaster };
}

function holm(ps) {
  const order = ps.map((p, i) => [p, i]).sort((a, b) => a[0] - b[0]);
  const adj = new Array(ps.length);
  let running = 0;
  order.forEach(([p, i], rank) => {
    running = Math.max(running, Math.min(1, p * (ps.length - rank)));
    adj[i] = running;
  });
  return adj;
}

// Least-squares slope of ln(median) on ln(scale): 0 is flat, 1 grows with the data.
function growth(points) {
  const pts = points.filter((p) => Number.isFinite(p.median) && p.median > 0 && p.scale > 0);
  if (pts.length < 2) return null;
  const xs = pts.map((p) => Math.log(p.scale));
  const ys = pts.map((p) => Math.log(p.median));
  const mx = xs.reduce((a, b) => a + b, 0) / xs.length;
  const my = ys.reduce((a, b) => a + b, 0) / ys.length;
  let num = 0;
  let den = 0;
  for (let i = 0; i < xs.length; i++) {
    num += (xs[i] - mx) * (ys[i] - my);
    den += (xs[i] - mx) ** 2;
  }
  return den === 0 ? null : num / den;
}

// ---------- cells ----------

const cells = new Map();
for (const s of samples) {
  const key = `${s.series}\u0000${s.scale}\u0000${s.phase}`;
  let c = cells.get(key);
  if (!c) cells.set(key, (c = { series: s.series, scale: s.scale, phase: s.phase, values: [], errors: 0 }));
  c.values.push(s.ok ? s.ms : Infinity);
  if (!s.ok) c.errors++;
}
for (const c of cells.values()) {
  c.values.sort(cmp);
  c.n = c.values.length;
  c.median = median(c.values);
  c.p95 = quantile(c.values, 0.95);
  c.ci = c.n >= 2 ? ci(bootMedians(c.values, opts.boot)) : [c.median, c.median];
}

const seriesNames = [...new Set(samples.map((s) => s.series))].sort();
const scales = [...new Set(samples.map((s) => s.scale))].sort((a, b) => a - b);
const maxScale = scales[scales.length - 1];
const cell = (series, scale, phase) => cells.get(`${series}\u0000${scale}\u0000${phase}`);

const comparisons = [];
for (const series of seriesNames) {
  for (const scale of scales) {
    const b = cell(series, scale, "before");
    const a = cell(series, scale, "after");
    if (!b || !a) continue;
    const { p, pAfterFaster } = mannWhitney(b.values, a.values);
    const bb = bootMedians(b.values, opts.boot);
    const ab = bootMedians(a.values, opts.boot);
    const ratios = [];
    for (let i = 0; i < opts.boot; i++) if (Number.isFinite(ab[i]) && Number.isFinite(bb[i]) && bb[i] > 0) ratios.push(ab[i] / bb[i]);
    comparisons.push({
      series,
      scale,
      p,
      pAfterFaster,
      ratio: Number.isFinite(a.median) && Number.isFinite(b.median) && b.median > 0 ? a.median / b.median : null,
      ratioCi: ratios.length > opts.boot / 2 ? ci(ratios) : null,
    });
  }
}
holm(comparisons.map((c) => c.p)).forEach((p, i) => {
  comparisons[i].pHolm = p;
  comparisons[i].significant = p < opts.alpha;
});

function verdict(series, phase) {
  const pts = scales.map((scale) => cell(series, scale, phase)).filter(Boolean);
  if (pts.length === 0) return null;
  const top = pts[pts.length - 1];
  const exp = growth(pts);
  const errors = pts.reduce((a, c) => a + c.errors, 0);
  let status = "ok";
  if (errors > 0 || !(top.median <= opts.budgetMs)) status = "breaks";
  else if ((exp !== null && exp >= 0.5) || !(top.p95 <= opts.budgetMs)) status = "degrades";
  return { status, growth: exp, errors, topScale: top.scale, topMedian: top.median, topP95: top.p95 };
}

const rows = seriesNames.map((series) => {
  const before = verdict(series, "before");
  const after = verdict(series, "after");
  const top = comparisons.find((c) => c.series === series && c.scale === maxScale) ?? null;
  return { series, before, after, top };
});

// ---------- output ----------

const unit = opts.metric;
const U = opts.metric === "ms" ? " ms" : ` ${opts.metric}`;
const fmtMs = (v) => (v === null || v === undefined ? "–" : !Number.isFinite(v) ? "fail" : v >= 100 ? v.toFixed(0) : v >= 10 ? v.toFixed(1) : v.toFixed(2));
const fmtP = (p) => (p < 0.001 ? "<0.001" : p.toFixed(3));
const fmtX = (v) => (v >= 10 ? `${v.toFixed(0)}x` : `${v.toFixed(2)}x`);
const fmtExp = (e) => (e === null ? "–" : e.toFixed(2));
const jsonNum = (v) => (Number.isFinite(v) ? v : null);

mkdirSync(opts.out, { recursive: true });

const summary = {
  options: { metric: opts.metric, budgetMs: opts.budgetMs, alpha: opts.alpha, boot: opts.boot, seed: opts.seed },
  scales,
  cells: [...cells.values()].map((c) => ({
    series: c.series,
    scale: c.scale,
    phase: c.phase,
    n: c.n,
    errors: c.errors,
    medianMs: jsonNum(c.median),
    p95Ms: jsonNum(c.p95),
    medianCiMs: c.ci.map(jsonNum),
  })),
  comparisons: comparisons.map((c) => ({ ...c, ratio: jsonNum(c.ratio), ratioCi: c.ratioCi?.map(jsonNum) ?? null })),
  verdicts: rows.map((r) => ({
    series: r.series,
    before: r.before && { ...r.before, topMedian: jsonNum(r.before.topMedian), topP95: jsonNum(r.before.topP95) },
    after: r.after && { ...r.after, topMedian: jsonNum(r.after.topMedian), topP95: jsonNum(r.after.topP95) },
  })),
};
writeFileSync(join(opts.out, "summary.json"), `${JSON.stringify(summary, null, 2)}\n`);

const md = [];
md.push(`# Load test results`, "");
md.push(`Scales: ${scales.map((s) => `${s}x`).join(", ")}. Metric: ${opts.metric}. Budget: ${opts.budgetMs}${U} median at the top scale. Growth is the slope of log median on log scale (0 flat, 1 linear in the data). Speedup is the before median over the after median at the top scale. p-values are two-sided Mann-Whitney U, Holm-corrected across ${comparisons.length} comparisons, alpha ${opts.alpha}. Medians carry 95% bootstrap intervals (${opts.boot} resamples).`, "");
md.push(`| Query | Before @${maxScale}x (${unit}) | Growth before | Verdict before | After @${maxScale}x (${unit}) | Growth after | Speedup (95% CI) | p (Holm) | Verdict after |`);
md.push("| --- | ---: | ---: | --- | ---: | ---: | ---: | ---: | --- |");
for (const r of rows) {
  const b = r.before;
  const a = r.after;
  const t = r.top;
  const change = t && t.ratio !== null && t.ratio > 0 ? `${fmtX(1 / t.ratio)}${t.ratioCi ? ` [${fmtX(1 / t.ratioCi[1])}, ${fmtX(1 / t.ratioCi[0])}]` : ""}` : t ? "fail" : "–";
  md.push(`| ${r.series} | ${fmtMs(b?.topMedian)} | ${fmtExp(b?.growth ?? null)} | ${b?.status ?? "–"} | ${fmtMs(a?.topMedian)} | ${fmtExp(a?.growth ?? null)} | ${change} | ${t ? `${fmtP(t.pHolm)}${t.significant ? "" : " (ns)"}` : "–"} | ${a?.status ?? "–"} |`);
}
md.push("", "## Every cell", "", `| Query | Scale | Phase | n | Errors | Median (95% CI) ${unit} | p95 ${unit} |`, "| --- | ---: | --- | ---: | ---: | --- | ---: |");
for (const series of seriesNames) {
  for (const scale of scales) {
    for (const phase of ["before", "after"]) {
      const c = cell(series, scale, phase);
      if (c) md.push(`| ${series} | ${scale}x | ${phase} | ${c.n} | ${c.errors} | ${fmtMs(c.median)} (${fmtMs(c.ci[0])}–${fmtMs(c.ci[1])}) | ${fmtMs(c.p95)} |`);
    }
  }
}
const small = [...cells.values()].filter((c) => c.n < 30);
if (small.length) md.push("", `Warning: ${small.length} cell(s) have fewer than 30 samples. Their intervals and p-values are weak.`);
const report = `${md.join("\n")}\n`;
writeFileSync(join(opts.out, "report.md"), report);

// ---------- chart ----------

const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const colors = { before: "#8a5a00", after: "#1d4ed8", budget: "#b91c1c", grid: "#e5e7eb", axis: "#6b7280", text: "#111827" };
const panelW = 340;
const panelH = 240;
const pad = { l: 52, r: 14, t: 44, b: 34 };
const cols = Math.min(3, seriesNames.length);
const gridRows = Math.ceil(seriesNames.length / cols);
const headerH = 58;
const width = cols * panelW + 16;
const height = headerH + gridRows * panelH + 10;

const finite = [...cells.values()].flatMap((c) => [c.median, c.ci[0], c.ci[1]]).filter((v) => Number.isFinite(v) && v > 0);
let yMin = Math.min(...finite, opts.budgetMs);
let yMax = Math.max(...finite, opts.budgetMs);
yMin = 10 ** Math.floor(Math.log10(yMin));
yMax = 10 ** Math.ceil(Math.log10(yMax));
if (yMin === yMax) yMax = yMin * 10;
const xMin = Math.log10(scales[0]);
const xMax = Math.log10(maxScale);

const svg = [];
svg.push(`<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" font-family="ui-sans-serif, system-ui, -apple-system, Segoe UI, sans-serif" font-size="11">`);
svg.push(`<rect width="100%" height="100%" fill="#ffffff"/>`);
svg.push(`<text x="16" y="24" font-size="15" font-weight="600" fill="${colors.text}">Median ${opts.metric === "ms" ? "latency" : esc(opts.metric)} by data scale (log-log, 95% CI)</text>`);
const legendY = 44;
svg.push(`<line x1="16" x2="36" y1="${legendY - 4}" y2="${legendY - 4}" stroke="${colors.before}" stroke-width="2" stroke-dasharray="5 3"/><text x="42" y="${legendY}" fill="${colors.text}">before</text>`);
svg.push(`<line x1="96" x2="116" y1="${legendY - 4}" y2="${legendY - 4}" stroke="${colors.after}" stroke-width="2.5"/><text x="122" y="${legendY}" fill="${colors.text}">after</text>`);
svg.push(`<line x1="168" x2="188" y1="${legendY - 4}" y2="${legendY - 4}" stroke="${colors.budget}" stroke-width="1" stroke-dasharray="2 3"/><text x="194" y="${legendY}" fill="${colors.text}">budget ${opts.budgetMs}${U}</text>`);
svg.push(`<text x="300" y="${legendY}" fill="${colors.budget}">× failed</text>`);

seriesNames.forEach((series, i) => {
  const ox = 8 + (i % cols) * panelW;
  const oy = headerH + Math.floor(i / cols) * panelH;
  const w = panelW - pad.l - pad.r;
  const h = panelH - pad.t - pad.b;
  const X = (s) => ox + pad.l + (xMax === xMin ? w / 2 : ((Math.log10(s) - xMin) / (xMax - xMin)) * w);
  const Y = (v) => oy + pad.t + h - ((Math.log10(v) - Math.log10(yMin)) / (Math.log10(yMax) - Math.log10(yMin))) * h;
  const r = rows.find((x) => x.series === series);
  const title = series.length > 44 ? `${series.slice(0, 43)}…` : series;
  svg.push(`<text x="${ox + pad.l}" y="${oy + 16}" font-size="12" font-weight="600" fill="${colors.text}">${esc(title)}</text>`);
  const sub = [r.before && `before ${r.before.status}, growth ${fmtExp(r.before.growth)}`, r.after && `after ${r.after.status}, growth ${fmtExp(r.after.growth)}`].filter(Boolean).join(" · ");
  svg.push(`<text x="${ox + pad.l}" y="${oy + 31}" fill="${colors.axis}">${esc(sub)}</text>`);
  for (let e = Math.log10(yMin); e <= Math.log10(yMax) + 1e-9; e++) {
    const v = 10 ** e;
    svg.push(`<line x1="${ox + pad.l}" x2="${ox + pad.l + w}" y1="${Y(v)}" y2="${Y(v)}" stroke="${colors.grid}"/>`);
    svg.push(`<text x="${ox + pad.l - 6}" y="${Y(v) + 4}" text-anchor="end" fill="${colors.axis}">${opts.metric === "ms" ? (v >= 1000 ? `${v / 1000}s` : `${v}ms`) : v >= 1000 ? `${v / 1000}k` : `${v}`}</text>`);
  }
  for (const s of scales) svg.push(`<text x="${X(s)}" y="${oy + pad.t + h + 16}" text-anchor="middle" fill="${colors.axis}">${s}x</text>`);
  svg.push(`<line x1="${ox + pad.l}" x2="${ox + pad.l + w}" y1="${Y(opts.budgetMs)}" y2="${Y(opts.budgetMs)}" stroke="${colors.budget}" stroke-dasharray="2 3"/>`);
  for (const phase of ["before", "after"]) {
    const pts = scales.map((s) => cell(series, s, phase)).filter(Boolean);
    if (!pts.length) continue;
    const color = colors[phase];
    const dx = phase === "before" ? -3 : 3;
    const line = pts.filter((c) => Number.isFinite(c.median)).map((c) => `${X(c.scale) + dx},${Y(c.median)}`).join(" ");
    if (line) svg.push(`<polyline points="${line}" fill="none" stroke="${color}" stroke-width="${phase === "after" ? 2.5 : 2}"${phase === "before" ? ' stroke-dasharray="5 3"' : ""}/>`);
    for (const c of pts) {
      const x = X(c.scale) + dx;
      if (!Number.isFinite(c.median)) {
        const y = oy + pad.t + 6;
        svg.push(`<path d="M${x - 4},${y - 4}L${x + 4},${y + 4}M${x - 4},${y + 4}L${x + 4},${y - 4}" stroke="${colors.budget}" stroke-width="2"/>`);
        continue;
      }
      const hi = Number.isFinite(c.ci[1]) ? Y(c.ci[1]) : oy + pad.t;
      svg.push(`<line x1="${x}" x2="${x}" y1="${Y(c.ci[0])}" y2="${hi}" stroke="${color}" stroke-width="1.2"/>`);
      svg.push(`<circle cx="${x}" cy="${Y(c.median)}" r="3" fill="${color}"><title>${esc(`${series} ${c.scale}x ${phase}: median ${fmtMs(c.median)}${U}, n ${c.n}, errors ${c.errors}`)}</title></circle>`);
      if (c.errors > 0) svg.push(`<text x="${x + 5}" y="${Y(c.median) - 5}" fill="${colors.budget}" font-size="10">${c.errors} err</text>`);
    }
  }
});
svg.push("</svg>");
writeFileSync(join(opts.out, "chart.svg"), `${svg.join("\n")}\n`);

process.stdout.write(report);
