#!/usr/bin/env node
// CI baseline for one repo: runs, billed minutes, queue time, failure and
// cancel rates per workflow, and pull request open-to-merge time.
//
//   node measure.mjs [--repo owner/name] [--days 14] [--sample 30] [--out file.md]
//
// Read-only. Uses the gh CLI and its token. Billed minutes are each job's
// runtime rounded up to a whole minute, which is how both GitHub-hosted and
// Blacksmith runners bill; the Actions usage API does not cover Blacksmith.
// Billed minutes per workflow come from the newest --sample runs and are
// scaled to the run count, so they are an estimate. Say so when you quote them.
import { execFileSync } from "node:child_process";
import { writeFileSync } from "node:fs";

const args = process.argv.slice(2);
const opt = (name, fallback) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 ? args[i + 1] : fallback;
};
const gh = (path) => JSON.parse(execFileSync("gh", ["api", path], { encoding: "utf8", maxBuffer: 64 << 20 }));
const repo = opt("repo", null) ?? execFileSync("gh", ["repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"], { encoding: "utf8" }).trim();
const days = Number(opt("days", "14"));
const sample = Number(opt("sample", "30"));
const until = new Date();
const since = new Date(until.getTime() - days * 86400e3);
const day = (d) => d.toISOString().slice(0, 10);
const secs = (a, b) => (new Date(b) - new Date(a)) / 1000;
const pct = (xs, p) => {
  if (xs.length === 0) return null;
  const s = [...xs].sort((a, b) => a - b);
  return s[Math.min(s.length - 1, Math.floor(s.length * p))];
};
const dur = (s) => (s === null ? "" : s < 90 ? `${Math.round(s)} s` : s < 5400 ? `${Math.round(s / 60)} min` : `${(s / 3600).toFixed(1)} h`);

// The runs API stops at 1,000 results per query and its Link header does not
// always survive proxies, so page by hand, one day at a time.
const runs = [];
for (let d = new Date(since); d <= until; d = new Date(d.getTime() + 86400e3)) {
  for (let page = 1; page <= 10; page++) {
    const batch = gh(`repos/${repo}/actions/runs?created=${day(d)}&per_page=100&page=${page}`).workflow_runs;
    runs.push(...batch);
    if (batch.length < 100) break;
  }
}
const seen = new Set();
const unique = runs.filter((r) => !seen.has(r.id) && seen.add(r.id) && new Date(r.created_at) >= since);

const byWorkflow = new Map();
for (const r of unique) {
  const key = r.path.replace(".github/workflows/", "");
  if (!byWorkflow.has(key)) byWorkflow.set(key, []);
  byWorkflow.get(key).push(r);
}

const rows = [];
for (const [workflow, list] of byWorkflow) {
  const ran = list.filter((r) => r.status === "completed" && r.conclusion !== "skipped");
  const count = (c) => list.filter((r) => r.conclusion === c).length;
  const sampled = ran.slice(0, sample);
  let billed = 0;
  const queue = [];
  for (const r of sampled) {
    for (const job of gh(`repos/${repo}/actions/runs/${r.id}/jobs?per_page=100`).jobs) {
      if (!job.started_at || !job.completed_at || job.conclusion === "skipped") continue;
      billed += Math.ceil(Math.max(1, secs(job.started_at, job.completed_at)) / 60);
      queue.push(secs(job.created_at, job.started_at));
    }
  }
  const wall = ran.map((r) => secs(r.run_started_at, r.updated_at));
  rows.push({
    workflow,
    runs: list.length,
    failed: count("failure"),
    cancelled: count("cancelled"),
    skipped: count("skipped"),
    wall50: pct(wall, 0.5),
    wall90: pct(wall, 0.9),
    queue50: pct(queue, 0.5),
    billed: sampled.length ? Math.round((billed / sampled.length) * ran.length) : 0,
  });
}
rows.sort((a, b) => b.billed - a.billed);
const total = rows.reduce((n, r) => n + r.billed, 0) || 1;

const prs = [];
for (let page = 1; page <= 10; page++) {
  const batch = gh(`repos/${repo}/pulls?state=closed&sort=updated&direction=desc&per_page=100&page=${page}`);
  prs.push(...batch.filter((p) => p.merged_at && new Date(p.merged_at) >= since));
  if (batch.length < 100 || new Date(batch.at(-1).updated_at) < since) break;
}
const bot = (p) => p.user.type === "Bot" || p.head.ref.startsWith("devkit/") || p.head.ref.startsWith("release-please");
const held = (p) => p.labels.some((l) => l.name === "needs-human");
const cycle = (list) => list.map((p) => secs(p.created_at, p.merged_at));
const groups = [
  ["Auto-merge path", prs.filter((p) => !bot(p) && !held(p))],
  ["needs-human", prs.filter((p) => !bot(p) && held(p))],
  ["Bots, sync and release", prs.filter(bot)],
];

const out = [
  `# CI baseline: ${repo}`,
  "",
  `${day(since)} to ${day(until)}. ${unique.length} runs. Billed minutes are estimated from the newest ${sample} runs per workflow, each job rounded up to a whole minute.`,
  "",
  "| Workflow | Runs | Failed | Cancelled | Skipped | Wall p50 | Wall p90 | Queue p50 | Billed min | Share |",
  "| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |",
  ...rows.map((r) => `| ${r.workflow} | ${r.runs} | ${r.failed} | ${r.cancelled} | ${r.skipped} | ${dur(r.wall50)} | ${dur(r.wall90)} | ${dur(r.queue50)} | ${r.billed} | ${Math.round((100 * r.billed) / total)}% |`),
  "",
  "| Merged pull requests | Count | Open to merge p50 | p90 |",
  "| --- | --- | --- | --- |",
  ...groups.map(([name, list]) => `| ${name} | ${list.length} | ${dur(pct(cycle(list), 0.5))} | ${dur(pct(cycle(list), 0.9))} |`),
  "",
];
const text = out.join("\n");
const file = opt("out", null);
if (file) writeFileSync(file, text);
console.log(text);
