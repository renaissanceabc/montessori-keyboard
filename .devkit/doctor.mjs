#!/usr/bin/env node
// devkit@v1 managed. Edit in renaissanceabc/devkit.
const code = (text) => `\`${text}\``;
export const ENV_IGNORE_LINES = [".env", ".env.*", "!.env.example", "!.env.schema", "!.env.test"];
function gitignoreFindings(probe) {
  const out = [];
  const open = [".env", ".env.local", ".env.production"].filter((path) => probe.ignored(path) === false);
  const hidden = [".env.example", ".env.schema", ".env.test"].filter((path) => probe.ignored(path) === true);
  if (open.length > 0 || hidden.length > 0) {
    const parts = [
      open.length > 0 ? `does not ignore ${open.map(code).join(", ")}, so a file of real values can be committed` : "",
      hidden.length > 0 ? `ignores ${hidden.map(code).join(", ")}, which are meant to be committed` : ""
    ].filter(Boolean);
    out.push(`${code(".gitignore")} ${parts.join(", and ")}. Use these lines, in this order: ${ENV_IGNORE_LINES.map(code).join(", ")}.`);
  }
  const claude = [".claude/agents/x.md", ".claude/commands/x.md", ".claude/hooks/x.sh"].filter((path) => probe.ignored(path) === true).map((path) => path.slice(0, path.lastIndexOf("/")));
  if (claude.length > 0) {
    out.push(`${code(".gitignore")} hides ${claude.map(code).join(", ")}. A hook, command, or subagent added there would never be committed, so it would run on one machine only. Un-ignore ${claude.length === 1 ? "it" : "them"}.`);
  }
  return out;
}
function turboFindings(probe) {
  const turbo = probe.read("turbo.json") ?? probe.read("turbo.jsonc");
  if (turbo === null || /"agentGuidance"\s*:\s*false/.test(turbo))
    return [];
  return [`${code("turbo.json")} does not set ${code('"agentGuidance": false')}, so Turborepo writes its own block into ${code("AGENTS.md")} next to devkit's. Set it.`];
}
const runners = new Set(["npx", "bunx", "pnpx"]);
export function unpinnedPackage(args) {
  const pkg = args.find((arg) => !arg.startsWith("-"));
  if (!pkg)
    return null;
  const at = pkg.lastIndexOf("@");
  const version = at > 0 ? pkg.slice(at + 1) : "";
  return /^\d+\.\d+\.\d+/.test(version) ? null : pkg;
}
function mcpFindings(probe) {
  const out = [];
  for (const file of [".mcp.json", ".cursor/mcp.json"]) {
    const text = probe.read(file);
    if (text === null)
      continue;
    let servers;
    try {
      servers = JSON.parse(text).mcpServers ?? {};
    } catch {
      out.push(`${code(file)} is not valid JSON, so its MCP servers could not be checked.`);
      continue;
    }
    const loose = [];
    for (const [name, server] of Object.entries(servers)) {
      if (typeof server?.command !== "string" || !Array.isArray(server.args))
        continue;
      const args = server.args.filter((arg) => typeof arg === "string");
      const command = server.command.split("/").pop();
      const rest = runners.has(command) ? args : ["pnpm", "yarn", "bun"].includes(command) && ["dlx", "x"].includes(args[0] ?? "") ? args.slice(1) : null;
      if (!rest)
        continue;
      const pkg = unpinnedPackage(rest);
      if (pkg)
        loose.push(`${name} (${pkg})`);
    }
    if (loose.length > 0) {
      out.push(`${code(file)} runs ${loose.map(code).join(", ")} without a version, so every session downloads and runs whatever was published last. Pin each to an exact version, such as ${code("name@1.2.3")}.`);
    }
  }
  return out;
}
const usesLine = /^\s*(?:-\s*)?uses:\s*["']?([^\s"'#]+)/;
export function unpinnedActions(workflow) {
  const out = [];
  for (const line of workflow.split(`
`)) {
    const ref = usesLine.exec(line)?.[1];
    if (!ref || ref.startsWith("./") || ref.startsWith("docker://") || ref.startsWith("renaissanceabc/"))
      continue;
    if (!/@[0-9a-f]{40}$/.test(ref))
      out.push(ref);
  }
  return out;
}
export function workflowJobs(workflow) {
  const lines = workflow.split(`
`);
  const start = lines.findIndex((line) => /^jobs:\s*(#.*)?$/.test(line));
  if (start < 0)
    return [];
  const jobs = [];
  let indent = -1;
  for (const line of lines.slice(start + 1)) {
    if (/^\S/.test(line))
      break;
    if (line.trim() === "" || line.trim().startsWith("#")) {
      jobs.at(-1)?.body.push(line);
      continue;
    }
    const lead = line.length - line.trimStart().length;
    if (indent < 0)
      indent = lead;
    const key = lead === indent ? /^\s*([\w-]+):/.exec(line)?.[1] : undefined;
    if (key)
      jobs.push({ id: key, body: [], indent });
    else
      jobs.at(-1)?.body.push(line);
  }
  return jobs;
}
const jobKey = (job, key) => new RegExp(`^ {${job.indent + 2}}${key}:`);
export function untimedJobs(workflow) {
  return workflowJobs(workflow).filter((job) => !job.body.some((line) => jobKey(job, "uses").test(line))).filter((job) => !job.body.some((line) => jobKey(job, "timeout-minutes").test(line))).map((job) => job.id);
}
export function hostedRunners(workflow) {
  const out = [];
  for (const job of workflowJobs(workflow)) {
    const line = job.body.find((l) => jobKey(job, "runs-on").test(l));
    const label = line && /runs-on:\s*["']?((?:ubuntu|macos|windows)-[\w.-]+)/.exec(line)?.[1];
    if (label && !line.includes("#"))
      out.push(`${job.id} (${label})`);
  }
  return out;
}
export function prWithoutConcurrency(workflow) {
  const on = /^(?:on|"on"|'on'):(.*(?:\n(?:[ \t].*|\s*))*)/m.exec(workflow)?.[1] ?? "";
  if (!/(^|[\s\[,])pull_request(?=\s*[:,\]]|\s*$)/m.test(on))
    return false;
  return !/^\s*concurrency:/m.test(workflow);
}
function ciFindings(probe) {
  const untimed = [];
  const hosted = [];
  const loose = [];
  for (const name of probe.list(".github/workflows").sort()) {
    if (!/\.ya?ml$/.test(name) || name.startsWith("devkit-"))
      continue;
    const body = probe.read(`.github/workflows/${name}`) ?? "";
    const jobs = untimedJobs(body);
    if (jobs.length > 0)
      untimed.push(`${name} (${jobs.join(", ")})`);
    const runners = hostedRunners(body);
    if (runners.length > 0)
      hosted.push(`${name}: ${runners.join(", ")}`);
    if (prWithoutConcurrency(body))
      loose.push(name);
  }
  const list = (items) => items.slice(0, 8).map(code).join(", ") + (items.length > 8 ? `, and ${items.length - 8} more` : "");
  const out = [];
  if (untimed.length > 0) {
    out.push(`Jobs with no ${code("timeout-minutes")}: ${list(untimed)}. A hung job runs for GitHub's default of 6 hours and keeps billing. Set a limit a little above the job's slowest normal run.`);
  }
  if (loose.length > 0) {
    out.push(`Pull request workflows with no ${code("concurrency")}: ${list(loose)}. Each push leaves the superseded run going. Add ${code("concurrency")} keyed on the pull request number with ${code("cancel-in-progress: true")}.`);
  }
  if (hosted.length > 0) {
    out.push(`Jobs on GitHub-hosted runners: ${list(hosted)}. In a private repo these bill GitHub Actions minutes (macOS at ten times the Linux rate), while devkit's workflows use Blacksmith. Move Linux jobs to ${code("blacksmith-2vcpu-ubuntu-2404")}, or keep the label and put a comment on the ${code("runs-on")} line saying why.`);
  }
  return out;
}
function workflowFindings(probe, config) {
  const out = [];
  const loose = [];
  for (const name of probe.list(".github/workflows").sort()) {
    if (!/\.ya?ml$/.test(name) || name.startsWith("devkit-"))
      continue;
    const refs = unpinnedActions(probe.read(`.github/workflows/${name}`) ?? "");
    if (refs.length > 0)
      loose.push(`${name} (${[...new Set(refs)].join(", ")})`);
  }
  if (loose.length > 0) {
    const shown = loose.slice(0, 8).map(code).join(", ");
    out.push(`Actions pinned to a tag, not a commit: ${shown}${loose.length > 8 ? `, and ${loose.length - 8} more files` : ""}. A tag can be moved to other code. Pin each to a full commit SHA with the version in a comment; Dependabot's ${code("github-actions")} updates keep it current.`);
  }
  const stock = probe.read(".github/workflows/claude.yml");
  if (stock !== null && config.mention === "claude") {
    out.push(`${code(".github/workflows/claude.yml")} is still here next to ${code("devkit-mention.yml")}, so two runs answer every mention. Delete ${code("claude.yml")}.`);
  } else if (stock !== null && !/--model\b/.test(stock)) {
    out.push(`${code(".github/workflows/claude.yml")} answers mentions with no pinned model. Set ${code("mention: claude")} in ${code(".devkit.yml")} to get devkit's workflow, then delete ${code("claude.yml")}.`);
  }
  return out;
}
export function baselineChecks(probe, config) {
  return [...gitignoreFindings(probe), ...turboFindings(probe), ...mcpFindings(probe), ...workflowFindings(probe, config), ...ciFindings(probe)];
}

// Runs the same repo checks a sync pull request lists, against this checkout,
// with no devkit clone: `node .devkit/doctor.mjs`. Sync can't fix these files,
// so each finding says the change to make. Exits 1 when there are findings.
import { execFileSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

function repoRoot() {
  try {
    return execFileSync("git", ["rev-parse", "--show-toplevel"], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
  } catch {
    return process.cwd();
  }
}

const root = repoRoot();
const probe = {
  read: (path) => {
    try {
      return readFileSync(join(root, path), "utf8");
    } catch {
      return null;
    }
  },
  list: (dir) => {
    try {
      return readdirSync(join(root, dir));
    } catch {
      return [];
    }
  },
  ignored: (path) => {
    try {
      execFileSync("git", ["check-ignore", "--no-index", "-q", "--", path], { cwd: root, stdio: "ignore" });
      return true;
    } catch (error) {
      return error && error.status === 1 ? false : null;
    }
  },
};

const findings = baselineChecks(probe, { mention: "none" });
if (findings.length === 0) {
  console.log("devkit doctor: no findings.");
} else {
  console.log(`devkit doctor: ${findings.length} finding${findings.length === 1 ? "" : "s"}.\n`);
  findings.forEach((finding, i) => console.log(`${i + 1}. ${finding}\n`));
  process.exitCode = 1;
}
