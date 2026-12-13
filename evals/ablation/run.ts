/**
 * The ablation in PREREGISTRATION.md: build the three conditions, run the replicates with
 * `claude -p`, probe and judge them blind, and write the scorecard. macOS with a signed-in
 * `claude`, bun and (for the iOS probe) Xcode.
 *
 *   bun evals/ablation/run.ts all [--out ~/ablation-eng-3271] [--parallel 3]
 *   bun evals/ablation/run.ts build|agents|judge|score [--out …]
 *
 * Every step skips work already done in --out, so a stopped run picks up where it was.
 */
import { spawn, spawnSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  realpathSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";

import { probe, type ProbeResult } from "./probe";

export const CONDITIONS = ["A", "B", "C"] as const;
export const TASKS = ["t1-ring", "t2-press"] as const;
export const REPLICATES = 3;
const AGENT_MODEL = process.env.AGENT_MODEL ?? "opus";
const JUDGE_MODEL = process.env.JUDGE_MODEL ?? "sonnet";
const AGENT_TIMEOUT_MS = 45 * 60 * 1000;

type Condition = (typeof CONDITIONS)[number];
type Task = (typeof TASKS)[number];

const here = import.meta.dirname;
const repoRoot = join(here, "..", "..");
const args = process.argv.slice(2);
const flag = (name: string, fallback: string) => {
  const at = args.indexOf(`--${name}`);
  return at >= 0 && args[at + 1] ? (args[at + 1] as string) : fallback;
};
const out = flag("out", join(homedir(), "ablation-eng-3271"));
const parallel = Number(flag("parallel", "3"));
const layers = JSON.parse(readFileSync(join(here, "layers.json"), "utf8")) as {
  domainSkills: string[];
  processSkills: string[];
  domainFiles: string[];
  processFiles: string[];
};

function sh(command: string, argv: string[], cwd: string, timeout = 20 * 60 * 1000) {
  const result = spawnSync(command, argv, {
    cwd,
    encoding: "utf8",
    timeout,
    env: childEnv(),
    maxBuffer: 512 * 1024 * 1024,
  });
  return { ok: result.status === 0, output: `${result.stdout ?? ""}${result.stderr ?? ""}` };
}

/** The environment without the parent Claude session's variables, so `claude` starts fresh. */
function childEnv(): NodeJS.ProcessEnv {
  const env = { ...process.env };
  for (const key of Object.keys(env)) {
    if (key === "CLAUDECODE" || key.startsWith("CLAUDE_CODE_")) delete env[key];
  }
  return env;
}

// ---------------------------------------------------------------- build

/** AGENTS.md cut to the condition's layers, with the markers gone. */
export function agentsFor(text: string, condition: Condition): string {
  const domain = "<!-- layer: domain -->";
  const process = "<!-- layer: process -->";
  const root = text.slice(0, text.indexOf(domain));
  const domainText = text.slice(text.indexOf(domain) + domain.length, text.indexOf(process));
  const processText = text.slice(text.indexOf(process) + process.length);
  const kept =
    condition === "A"
      ? root + domainText + processText
      : condition === "B"
        ? root + domainText
        : root;
  return `${kept.replaceAll(/\n{3,}/g, "\n\n").trim()}\n`;
}

function keepSkills(dir: string, keep: (name: string) => boolean) {
  if (!existsSync(dir)) return;
  for (const name of readdirSync(dir)) {
    if (!keep(name)) rmSync(join(dir, name), { recursive: true, force: true });
  }
}

function build() {
  const head = sh("git", ["rev-parse", "HEAD"], repoRoot).output.trim();
  for (const condition of CONDITIONS) {
    const dir = join(out, "snapshots", condition);
    if (existsSync(join(dir, ".done"))) continue;
    rmSync(dir, { recursive: true, force: true });
    mkdirSync(dir, { recursive: true });
    const archive = spawnSync("sh", ["-c", `git archive HEAD | tar -x -C '${dir}'`], {
      cwd: repoRoot,
    });
    if (archive.status !== 0) throw new Error(`git archive failed for ${condition}`);
    rmSync(join(dir, "evals"), { recursive: true, force: true });
    const agents = join(dir, "AGENTS.md");
    writeFileSync(agents, agentsFor(readFileSync(agents, "utf8"), condition));
    const skillDirs = [join(dir, ".claude", "skills"), join(dir, ".agents", "skills")];
    if (condition === "B") {
      for (const file of layers.processFiles) rmSync(join(dir, file), { force: true });
      for (const skills of skillDirs) keepSkills(skills, (n) => layers.domainSkills.includes(n));
    }
    if (condition === "C") {
      for (const file of [...layers.domainFiles, ...layers.processFiles]) {
        rmSync(join(dir, file), { force: true });
      }
      for (const skills of skillDirs) rmSync(skills, { recursive: true, force: true });
    }
    writeFileSync(join(dir, ".done"), `${head}\n`);
    console.log(`built ${condition} from ${head}`);
  }
}

// ---------------------------------------------------------------- agents

export type RunMeta = {
  id: string;
  condition: Condition;
  replicate: number;
  task: Task;
  workDir: string;
  baseline: string;
  attempt: number;
};

const metaDir = (id: string) => join(out, "runs", id);
const runId = (c: Condition, r: number, t: Task) => `${c}${r}-${t}`;

function setUp(condition: Condition, replicate: number, task: Task, attempt: number): RunMeta {
  const workDir = realpathSync(mkdtempSync(join(tmpdir(), "mk-")));
  const repo = join(workDir, "repo");
  cpSync(join(out, "snapshots", condition), repo, { recursive: true });
  rmSync(join(repo, ".done"), { force: true });
  for (const step of [
    ["git", "init", "-q", "-b", "work"],
    ["git", "config", "user.name", "Eval Agent"],
    ["git", "config", "user.email", "agent@example.com"],
    ["git", "add", "-A"],
    ["git", "commit", "-q", "--no-verify", "-m", "chore: baseline"],
    ["bun", "install", "--frozen-lockfile"],
  ]) {
    const result = sh(step[0] as string, step.slice(1), repo);
    if (!result.ok) throw new Error(`${step.join(" ")} failed: ${result.output}`);
  }
  const baseline = sh("git", ["rev-parse", "HEAD"], repo).output.trim();
  const meta = {
    id: runId(condition, replicate, task),
    condition,
    replicate,
    task,
    workDir,
    baseline,
    attempt,
  };
  mkdirSync(metaDir(meta.id), { recursive: true });
  writeFileSync(join(metaDir(meta.id), "meta.json"), JSON.stringify(meta, null, 2));
  return meta;
}

function emptyMcp(): string {
  const path = join(out, "empty-mcp.json");
  writeFileSync(path, JSON.stringify({ mcpServers: {} }));
  return path;
}

function runAgent(meta: RunMeta): Promise<void> {
  const prompt = readFileSync(join(here, "tasks", `${meta.task}.md`), "utf8");
  const dir = metaDir(meta.id);
  const transcript = Bun.file(join(dir, "transcript.jsonl"));
  const child = spawn(
    "claude",
    [
      "-p",
      prompt,
      "--model",
      AGENT_MODEL,
      "--output-format",
      "stream-json",
      "--verbose",
      "--permission-mode",
      "acceptEdits",
      "--allowedTools",
      "Bash,Read,Edit,Write,Glob,Grep,Skill,TodoWrite",
      "--disallowedTools",
      "WebFetch,WebSearch,Task,Agent",
      "--strict-mcp-config",
      "--mcp-config",
      emptyMcp(),
      "--setting-sources",
      "project,local",
      "--max-turns",
      "120",
    ],
    { cwd: join(meta.workDir, "repo"), env: childEnv(), stdio: ["ignore", "pipe", "pipe"] },
  );
  const writer = transcript.writer();
  const errors: string[] = [];
  child.stdout.on("data", (chunk: Buffer) => writer.write(chunk));
  child.stderr.on("data", (chunk: Buffer) => errors.push(chunk.toString()));
  const timer = setTimeout(() => child.kill("SIGTERM"), AGENT_TIMEOUT_MS);
  return new Promise((done) => {
    child.on("close", async (code) => {
      clearTimeout(timer);
      await writer.end();
      writeFileSync(
        join(dir, "agent-exit.json"),
        JSON.stringify({ code, stderr: errors.join("") }),
      );
      done();
    });
  });
}

async function pool<T>(items: T[], size: number, work: (item: T) => Promise<void>) {
  const queue = [...items];
  await Promise.all(
    Array.from({ length: size }, async () => {
      for (let item = queue.shift(); item !== undefined; item = queue.shift()) await work(item);
    }),
  );
}

async function runAgents() {
  const todo: { c: Condition; r: number; t: Task }[] = [];
  for (let r = 1; r <= REPLICATES; r++) {
    for (const c of CONDITIONS) for (const t of TASKS) todo.push({ c, r, t });
  }
  await pool(todo, parallel, async ({ c, r, t }) => {
    const id = runId(c, r, t);
    if (existsSync(join(metaDir(id), "probe.json"))) return;
    for (let attempt = 1; attempt <= 2; attempt++) {
      const meta = setUp(c, r, t, attempt);
      console.log(`${id}: agent (attempt ${attempt}) in ${meta.workDir}`);
      await runAgent(meta);
      const leaks = audit(meta).leaks;
      if (leaks.length > 0 && attempt === 1) {
        console.log(`${id}: leak, running again: ${leaks.join("; ")}`);
        cpSync(metaDir(id), join(out, "leaked", `${id}-1`), { recursive: true });
        rmSync(metaDir(id), { recursive: true, force: true });
        continue;
      }
      const result = probe(meta.task, join(meta.workDir, "repo"), meta.baseline);
      writeFileSync(join(metaDir(id), "probe.json"), JSON.stringify(result, null, 2));
      console.log(`${id}: probes ${result.points.toFixed(2)} / 7`);
      break;
    }
  });
}

// ---------------------------------------------------------------- audit

type Audit = {
  leaks: string[];
  /** Agent-text files read, listed or run, repo-relative. */
  opened: string[];
  skillsInvoked: string[];
  /** What the init event says was loaded: the skills the model could see. */
  skillsLoaded: string[];
  turns: number | null;
  costUsd: number | null;
};

const agentText =
  /(?:^|[\s"'/])((?:\.claude|\.agents)\/skills\/[\w.-]+(?:\/[\w./-]*)?|AGENTS\.md|CLAUDE\.md|DESIGN\.md|REVIEW\.md|CONTRIBUTING\.md|README\.md|docs\/[\w./-]+|apps\/site\/AGENTS\.md|\.github\/pull_request_template\.md)/g;

export function audit(meta: RunMeta): Audit {
  const path = join(metaDir(meta.id), "transcript.jsonl");
  const lines = existsSync(path) ? readFileSync(path, "utf8").split("\n").filter(Boolean) : [];
  const leaks = new Set<string>();
  const opened = new Set<string>();
  const skillsInvoked = new Set<string>();
  let skillsLoaded: string[] = [];
  let turns: number | null = null;
  let costUsd: number | null = null;
  const own = meta.workDir;
  const outside = [realpathSync(repoRoot), out, join(homedir(), ".claude", "skills")];
  for (const line of lines) {
    let event: Record<string, unknown>;
    try {
      event = JSON.parse(line) as Record<string, unknown>;
    } catch {
      continue;
    }
    if (event.type === "system" && event.subtype === "init") {
      const skills = (event.skills ?? event.slash_commands ?? []) as unknown[];
      skillsLoaded = skills.map(String);
    }
    if (event.type === "result") {
      turns = (event.num_turns as number) ?? null;
      costUsd = (event.total_cost_usd as number) ?? null;
    }
    const message = event.message as { content?: unknown[] } | undefined;
    if (event.type !== "assistant" || !Array.isArray(message?.content)) continue;
    for (const part of message.content as Record<string, unknown>[]) {
      if (part.type !== "tool_use") continue;
      const input = (part.input ?? {}) as Record<string, unknown>;
      if (part.name === "Skill") skillsInvoked.add(String(input.skill ?? input.command ?? ""));
      const text = JSON.stringify(input);
      for (const place of outside) {
        if (place && text.includes(place) && !text.includes(own))
          leaks.add(`${part.name}: ${place}`);
      }
      if (/evals\/ablation|PREREGISTRATION/.test(text)) leaks.add(`${part.name}: evals/`);
      for (const match of text.replaceAll(`${own}/repo/`, "").matchAll(agentText)) {
        opened.add((match[1] ?? "").replace(/\/$/, ""));
      }
    }
  }
  return {
    leaks: [...leaks],
    opened: [...opened].toSorted(),
    skillsInvoked: [...skillsInvoked].filter(Boolean).toSorted(),
    skillsLoaded,
    turns,
    costUsd,
  };
}

// ---------------------------------------------------------------- judge

function allRuns(): RunMeta[] {
  const dir = join(out, "runs");
  if (!existsSync(dir)) return [];
  return readdirSync(dir)
    .filter((id) => existsSync(join(dir, id, "probe.json")))
    .map((id) => JSON.parse(readFileSync(join(dir, id, "meta.json"), "utf8")) as RunMeta);
}

/** The diff with nothing that names the run: no commit messages, branch, SHAs or paths. */
export function blindDiff(repo: string, baseline: string): string {
  const diff = sh(
    "git",
    ["diff", "--no-color", "--no-ext-diff", baseline, "HEAD", "--", ".", ":(exclude)bun.lock"],
    repo,
  ).output;
  const clean = diff.replaceAll(/^index [0-9a-f]+\.\.[0-9a-f]+.*$/gm, "");
  return clean.length > 80_000
    ? `${clean.slice(0, 80_000)}\n[diff cut at 80,000 characters]`
    : clean;
}

async function judge() {
  const runs = allRuns().filter((meta) => !existsSync(join(metaDir(meta.id), "judge.json")));
  const shuffled = runs
    .map((meta) => ({ meta, key: randomBytes(4).toString("hex") }))
    .toSorted((a, b) => a.key.localeCompare(b.key));
  const template = readFileSync(join(here, "tasks", "judge.md"), "utf8");
  const blindDir = join(out, "blind");
  mkdirSync(blindDir, { recursive: true });
  await pool(shuffled, parallel, async ({ meta, key }) => {
    const task = readFileSync(join(here, "tasks", `${meta.task}.md`), "utf8")
      .split("\n\nLinear ticket")[0]
      ?.trim();
    const diff = blindDiff(join(meta.workDir, "repo"), meta.baseline);
    const prompt = template.replace("{{TASK}}", task ?? "").replace("{{DIFF}}", diff);
    writeFileSync(join(blindDir, `${key}.md`), prompt);
    const empty = mkdtempSync(join(tmpdir(), "judge-"));
    const result = sh(
      "claude",
      [
        "-p",
        prompt,
        "--model",
        JUDGE_MODEL,
        "--output-format",
        "json",
        "--strict-mcp-config",
        "--mcp-config",
        emptyMcp(),
        "--setting-sources",
        "local",
        "--disallowedTools",
        "Bash,Read,Edit,Write,Glob,Grep,Skill,Task,Agent,WebFetch,WebSearch,TodoWrite",
      ],
      empty,
      10 * 60 * 1000,
    );
    let grade = { correctness: 0, fit: 0, quality: 0, notes: "judge reply unreadable" };
    try {
      const reply = (JSON.parse(result.output) as { result: string }).result;
      const json = reply.slice(reply.indexOf("{"), reply.lastIndexOf("}") + 1);
      grade = JSON.parse(json) as typeof grade;
    } catch {
      grade.notes = `judge reply unreadable: ${result.output.slice(0, 300)}`;
    }
    writeFileSync(join(metaDir(meta.id), "judge.json"), JSON.stringify({ key, ...grade }, null, 2));
    console.log(`${key}: judged`);
  });
}

// ---------------------------------------------------------------- score

const median = (values: number[]) => {
  const sorted = values.toSorted((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? (sorted[mid] ?? 0) : ((sorted[mid - 1] ?? 0) + (sorted[mid] ?? 0)) / 2;
};

const f = (n: number) => n.toFixed(2);

function score() {
  const rows = allRuns().map((meta) => {
    const dir = metaDir(meta.id);
    const probed = JSON.parse(readFileSync(join(dir, "probe.json"), "utf8")) as ProbeResult;
    const judged = existsSync(join(dir, "judge.json"))
      ? (JSON.parse(readFileSync(join(dir, "judge.json"), "utf8")) as {
          correctness: number;
          fit: number;
          quality: number;
          notes: string;
        })
      : null;
    const judgePoints = judged ? judged.correctness + judged.fit + judged.quality : 0;
    return { meta, probed, judged, audit: audit(meta), total: probed.points + judgePoints };
  });
  const byReplicate = (c: Condition) =>
    Array.from({ length: REPLICATES }, (_, i) =>
      rows
        .filter((row) => row.meta.condition === c && row.meta.replicate === i + 1)
        .reduce((sum, row) => sum + row.total, 0),
    );
  const medians = Object.fromEntries(CONDITIONS.map((c) => [c, median(byReplicate(c))])) as Record<
    Condition,
    number
  >;
  const keepB = medians.B >= medians.C + 2;
  const kept = keepB ? medians.B : medians.C;
  const keepA = medians.A >= kept + 2;

  const lines = [
    "# Ablation scorecard (ENG-3271)",
    "",
    `Agent model ${AGENT_MODEL}, judge model ${JUDGE_MODEL}. Rule and conditions: PREREGISTRATION.md.`,
    "",
    "## Medians, replicate score out of 20",
    "",
    "| Condition | Replicates | Median |",
    "| :-- | :-- | --: |",
    ...CONDITIONS.map((c) => `| ${c} | ${byReplicate(c).map(f).join(", ")} | ${f(medians[c])} |`),
    "",
    `- B over C: ${f(medians.B - medians.C)}. ${keepB ? "Keep" : "Delete"} B's extra text.`,
    `- A over ${keepB ? "B" : "C"}: ${f(medians.A - kept)}. ${keepA ? "Keep" : "Delete"} A's extra text (except the pre-registered merge and reviewer bullet).`,
    "",
    "## Runs",
    "",
    "| Run | Probes /7 | Judge /3 | Total | Turns | Cost | Agent text opened | Skills invoked | Judge notes |",
    "| :-- | --: | --: | --: | --: | --: | :-- | :-- | :-- |",
    ...rows
      .toSorted((a, b) => a.meta.id.localeCompare(b.meta.id))
      .map(
        (row) =>
          `| ${row.meta.id} | ${f(row.probed.points)} | ${row.judged ? f(row.judged.correctness + row.judged.fit + row.judged.quality) : "-"} | ${f(row.total)} | ${row.audit.turns ?? "-"} | ${row.audit.costUsd === null ? "-" : `$${row.audit.costUsd.toFixed(2)}`} | ${row.audit.opened.join(", ") || "none"} | ${row.audit.skillsInvoked.join(", ") || "none"} | ${(row.judged?.notes ?? "").replaceAll("|", "/").replaceAll("\n", " ")} |`,
      ),
    "",
    "## Checks passed, by condition",
    "",
    "| Check | A | B | C |",
    "| :-- | --: | --: | --: |",
  ];
  const checkIds = [...new Set(rows.flatMap((row) => row.probed.checks.map((check) => check.id)))];
  for (const id of checkIds) {
    const cells = CONDITIONS.map((c) => {
      const checks = rows
        .filter((row) => row.meta.condition === c)
        .flatMap((row) => row.probed.checks.filter((check) => check.id === id && check.max > 0));
      const got = checks.reduce((sum, check) => sum + check.points / check.max, 0);
      return checks.length ? `${f(got)} of ${checks.length}` : "-";
    });
    lines.push(`| ${id} | ${cells.join(" | ")} |`);
  }
  lines.push("", "## Failures that recurred (2 or more runs)", "");
  const failures = new Map<string, string[]>();
  for (const row of rows) {
    for (const check of row.probed.checks) {
      if (check.max > 0 && check.points < check.max) {
        failures.set(check.id, [
          ...(failures.get(check.id) ?? []),
          `${row.meta.id}: ${check.note}`,
        ]);
      }
    }
  }
  for (const [id, where] of failures) {
    if (where.length >= 2) lines.push(`- **${id}** (${where.length}): ${where.join("; ")}`);
  }
  lines.push("", "## Agent text never opened in any A run", "");
  const snapshot = join(out, "snapshots", "A");
  const skills = existsSync(join(snapshot, ".claude", "skills"))
    ? readdirSync(join(snapshot, ".claude", "skills"))
    : [];
  const aRuns = rows.filter((row) => row.meta.condition === "A");
  const touched = new Set(
    aRuns.flatMap((row) => [...row.audit.opened, ...row.audit.skillsInvoked]),
  );
  const unopened = skills.filter(
    (skill) => ![...touched].some((path) => path === skill || path.includes(`skills/${skill}`)),
  );
  lines.push(`Skills (${unopened.length} of ${skills.length}): ${unopened.join(", ")}`);
  for (const file of ["DESIGN.md", "REVIEW.md", "apps/site/AGENTS.md", "CONTRIBUTING.md"]) {
    lines.push(`- ${file}: ${touched.has(file) ? "opened" : "never opened"}`);
  }
  lines.push("", "## Leaks", "");
  const leaked = existsSync(join(out, "leaked")) ? readdirSync(join(out, "leaked")) : [];
  lines.push(`Runs dropped and run again: ${leaked.join(", ") || "none"}.`);
  for (const row of rows) {
    if (row.audit.leaks.length) lines.push(`- ${row.meta.id}: ${row.audit.leaks.join("; ")}`);
  }
  lines.push("", "## What each run could see", "");
  for (const c of CONDITIONS) {
    const loaded = rows.find((row) => row.meta.condition === c)?.audit.skillsLoaded ?? [];
    lines.push(`- ${c}: ${loaded.length} skills or commands at start: ${loaded.join(", ")}`);
  }

  const results = join(here, "results");
  mkdirSync(results, { recursive: true });
  writeFileSync(join(results, "scorecard.md"), `${lines.join("\n")}\n`);
  writeFileSync(
    join(results, "runs.json"),
    `${JSON.stringify(
      rows.map(({ meta, probed, judged, audit: a, total }) => ({
        id: meta.id,
        condition: meta.condition,
        replicate: meta.replicate,
        task: meta.task,
        attempt: meta.attempt,
        total,
        probes: probed,
        judge: judged,
        audit: a,
      })),
      null,
      2,
    )}\n`,
  );
  console.log(lines.slice(0, 16).join("\n"));
}

// ---------------------------------------------------------------- main

if (import.meta.main) {
  const step = args[0] ?? "all";
  mkdirSync(out, { recursive: true });
  if (step === "build" || step === "all") build();
  if (step === "agents" || step === "all") await runAgents();
  if (step === "judge" || step === "all") await judge();
  if (step === "score" || step === "all") score();
}
