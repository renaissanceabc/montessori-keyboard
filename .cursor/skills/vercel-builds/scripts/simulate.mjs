#!/usr/bin/env node
// Replays a branch's history through the repo's Vercel ignore step and counts
// what each project would build and skip, with and without the
// `lockfile: turbo` check. Run it from the repo root after `bun install`, so a local Turbo
// answers instead of npx.
//
//   node simulate.mjs --project apps/web [--project apps/api] [--branch develop]
//     [--commits 100] [--production] [--script .devkit/vercel-ignore.mjs]
//     [--config file.json] [--out file.md]
//
// Read-only: it runs git and Turbo against commits that already exist. Each
// commit is treated as one push. A project's base is the last commit it would
// have built, as Vercel's VERCEL_GIT_PREVIOUS_SHA is, so a skipped change
// rolls into the next diff. `--config` tries extras before they go into
// .devkit.yml. The workspace graph and tsconfig aliases are read from the
// working tree, not from each old commit, so a package added or removed
// inside the window counts for the whole window. Say so when you quote it.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const args = process.argv.slice(2);
const opt = (name, fallback) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 ? args[i + 1] : fallback;
};
const all = (name) => args.flatMap((arg, i) => (arg === `--${name}` ? [args[i + 1]] : []));
const git = (gitArgs) => execFileSync("git", gitArgs, { encoding: "utf8", maxBuffer: 64 << 20 }).trim();

const root = git(["rev-parse", "--show-toplevel"]);
const scriptPath = resolve(root, opt("script", ".devkit/vercel-ignore.mjs"));
if (!existsSync(scriptPath)) {
  console.error(`No ignore script at ${scriptPath}. Pass --script with a copy of devkit's baseline/vercel/vercel-ignore.mjs.`);
  process.exit(2);
}
const { evaluate } = await import(pathToFileURL(scriptPath).href);
if (typeof evaluate !== "function") {
  console.error(`${scriptPath} has no evaluate(). It predates the replay support; pass --script with the current devkit copy.`);
  process.exit(2);
}
const configPath = opt("config", join(dirname(scriptPath), "vercel-ignore.json"));
const config = existsSync(configPath) ? JSON.parse(readFileSync(configPath, "utf8")) : {};
const branch = opt("branch", config.base_branch ?? git(["rev-parse", "--abbrev-ref", "HEAD"]));
const count = Number(opt("commits", "100"));
const production = args.includes("--production");
const projects = all("project");
if (projects.length === 0) projects.push("");

// Oldest first. The oldest commit is the starting point every project built.
const commits = git(["rev-list", "--first-parent", `-n${count + 1}`, branch]).split("\n").filter(Boolean).reverse();
const subject = (sha) => git(["log", "-1", "--format=%s", sha]);

const tally = (turbo) => {
  const rows = [];
  for (const projectDir of projects) {
    let last = commits[0];
    let built = 0;
    const reasons = new Map();
    const asked = { turbo: 0, skipped: 0 };
    for (const sha of commits.slice(1)) {
      const env = { VERCEL_GIT_PREVIOUS_SHA: last, VERCEL_GIT_COMMIT_REF: branch, VERCEL_ENV: production ? "production" : "preview" };
      let result;
      try {
        result = evaluate({ root, projectDir, env, config: { ...config, lockfile: turbo ? "turbo" : undefined }, head: sha });
      } catch (error) {
        result = { build: true, reason: `error: ${error instanceof Error ? error.message : String(error)}` };
      }
      if (/\(Turbo\)|Turbo sees/.test(result.reason)) {
        asked.turbo++;
        if (!result.build) asked.skipped++;
      }
      // Group by reason. Package files group by package; a root file keeps its
      // name, because it is the one to move into skip_paths or a package.
      const reason = result.reason.replace(/\d+ changed/g, "N changed").replace(/^\S+ is in /, "a file in ");
      const key = `${result.build ? "build" : "skip"}: ${reason}`;
      const entry = reasons.get(key) ?? { n: 0, example: `${sha.slice(0, 9)} ${subject(sha)}` };
      entry.n++;
      reasons.set(key, entry);
      if (result.build) {
        built++;
        last = sha;
      }
    }
    rows.push({ projectDir: projectDir || "(repo root)", built, total: commits.length - 1, reasons, asked });
  }
  return rows;
};

const withTurbo = tally(true);
const without = tally(false);
const pct = (n, d) => (d === 0 ? "" : `${Math.round((100 * n) / d)} %`);

const lines = [
  `# Vercel build simulation: ${branch}, last ${commits.length - 1} first-parent commits${production ? " (production)" : " (preview)"}`,
  "",
  "| Project | Commits | Builds today (no step) | Builds, devkit step | Builds, devkit step + `lockfile: turbo` | Skipped, with `lockfile: turbo` | Lockfile checks Turbo narrowed |",
  "|---|---|---|---|---|---|---|",
];
withTurbo.forEach((row, i) => {
  const before = without[i];
  lines.push(`| ${row.projectDir} | ${row.total} | ${row.total} | ${before.built} | ${row.built} | ${pct(row.total - row.built, row.total)} | ${row.asked.skipped} of ${row.asked.turbo} |`);
});
for (const row of withTurbo) {
  lines.push("", `## ${row.projectDir}: why it builds or skips`, "", "| Count | Decision | Example commit |", "|---|---|---|");
  for (const [key, { n, example }] of [...row.reasons].sort((a, b) => b[1].n - a[1].n)) {
    lines.push(`| ${n} | ${key.replace(/\|/g, "\\|")} | ${example.replace(/\|/g, "\\|")} |`);
  }
}
const report = `${lines.join("\n")}\n`;
const out = opt("out", null);
if (out) writeFileSync(out, report);
process.stdout.write(report);
