#!/usr/bin/env node
// Reads git history and prints, as Markdown, the files that change most often and
// the pairs of files that change together. Pairs in different top-level folders are
// marked, because the layout hides that they belong together.
//
// node cochange.mjs [--since "12 months ago"] [--top 25] [--max-files 25] [--min-together 3] [path...]
//
// Commits that touch more than --max-files files (renames, formatting, dependency
// bumps) are skipped, since they say nothing about which pieces belong together.

import { execFileSync } from "node:child_process";

const IGNORED = [/(^|\/)(package-lock\.json|bun\.lockb?|pnpm-lock\.yaml|yarn\.lock|Cargo\.lock|Podfile\.lock|go\.sum)$/, /(^|\/)CHANGELOG\.md$/, /\.snap$/];

function parseArgs(argv) {
  const opts = { since: "12 months ago", top: 25, maxFiles: 25, minTogether: 3, paths: [] };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    const next = () => {
      const value = argv[++i];
      if (value === undefined) throw new Error(`${arg} needs a value`);
      return value;
    };
    if (arg === "--since") opts.since = next();
    else if (arg === "--top") opts.top = Number(next());
    else if (arg === "--max-files") opts.maxFiles = Number(next());
    else if (arg === "--min-together") opts.minTogether = Number(next());
    else if (arg === "--help" || arg === "-h") {
      console.log('node cochange.mjs [--since "12 months ago"] [--top 25] [--max-files 25] [--min-together 3] [path...]');
      process.exit(0);
    } else opts.paths.push(arg);
  }
  for (const [key, flag] of [["top", "--top"], ["maxFiles", "--max-files"], ["minTogether", "--min-together"]]) {
    if (!Number.isInteger(opts[key]) || opts[key] < 1) throw new Error(`${flag} must be a positive integer`);
  }
  return opts;
}

function readCommits(opts) {
  const args = ["log", "--no-merges", "--no-renames", `--since=${opts.since}`, "--name-only", "--format=%x00%H"];
  if (opts.paths.length) args.push("--", ...opts.paths);
  const out = execFileSync("git", args, { encoding: "utf8", maxBuffer: 1 << 30 });
  return out
    .split("\0")
    .slice(1)
    .map((chunk) => {
      const [sha, ...files] = chunk.split("\n").map((line) => line.trim()).filter(Boolean);
      return { sha, files: [...new Set(files)].filter((file) => !IGNORED.some((re) => re.test(file))) };
    });
}

function analyze(commits, opts) {
  const changes = new Map();
  const pairs = new Map();
  let used = 0;
  let skipped = 0;
  for (const { files } of commits) {
    if (files.length === 0) continue;
    if (files.length > opts.maxFiles) {
      skipped++;
      continue;
    }
    used++;
    const sorted = [...files].sort();
    for (const file of sorted) changes.set(file, (changes.get(file) ?? 0) + 1);
    for (let i = 0; i < sorted.length; i++) {
      for (let j = i + 1; j < sorted.length; j++) {
        const key = `${sorted[i]}\0${sorted[j]}`;
        pairs.set(key, (pairs.get(key) ?? 0) + 1);
      }
    }
  }
  const hot = [...changes].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0])).slice(0, opts.top);
  const coupled = [...pairs]
    .filter(([, together]) => together >= opts.minTogether)
    .map(([key, together]) => {
      const [a, b] = key.split("\0");
      const coupling = together / Math.min(changes.get(a), changes.get(b));
      return { a, b, together, coupling, crossFolder: topFolder(a) !== topFolder(b) };
    })
    .sort((x, y) => y.coupling - x.coupling || y.together - x.together || x.a.localeCompare(y.a))
    .slice(0, opts.top);
  return { used, skipped, hot, coupled };
}

function topFolder(path) {
  const parts = path.split("/");
  return parts.length > 2 ? parts.slice(0, 2).join("/") : parts.length === 2 ? parts[0] : ".";
}

function report({ used, skipped, hot, coupled }, opts) {
  const lines = [];
  lines.push(`# Co-change since ${opts.since}`, "");
  lines.push(`${used} commits read, ${skipped} skipped for touching more than ${opts.maxFiles} files.`, "");
  lines.push("## Most changed files", "", "| Changes | File |", "| ---: | --- |");
  for (const [file, count] of hot) lines.push(`| ${count} | \`${file}\` |`);
  lines.push("", `## Files that change together (at least ${opts.minTogether} commits)`, "");
  lines.push("Coupling is shared commits over the smaller file's commits. 100% means one never changes without the other.", "");
  lines.push("| Coupling | Together | Cross-folder | File A | File B |", "| ---: | ---: | :---: | --- | --- |");
  for (const pair of coupled) {
    lines.push(`| ${Math.round(pair.coupling * 100)}% | ${pair.together} | ${pair.crossFolder ? "yes" : ""} | \`${pair.a}\` | \`${pair.b}\` |`);
  }
  if (coupled.length === 0) lines.push("| | | | none | |");
  return lines.join("\n");
}

try {
  const opts = parseArgs(process.argv.slice(2));
  console.log(report(analyze(readCommits(opts), opts), opts));
} catch (error) {
  console.error(error.message);
  process.exit(1);
}
