#!/usr/bin/env node
// devkit@v1 managed. Edit in renaissanceabc/devkit.
// A Claude Code PreToolUse hook. It blocks three things the baseline rules forbid:
//   - an Edit or Write to a file devkit manages (.devkit/managed.txt lists them)
//   - a push that forces, pushes a tag, or lands on a protected branch,
//     and `gh release create`, which makes a tag
//   - a Read, or a Bash reader such as `cat`, of a `.env` file that can hold
//     secret values (.env.example, .env.schema and .env.test are fine)
// Exit 2 blocks the call and shows stderr to Claude. Exit 0 lets the normal
// permission flow decide. A fault in this script never blocks: it exits 1,
// which Claude Code reports and ignores.
//
// Usage: devkit-guard.mjs [--protected main,develop]   (JSON on stdin)
// The branch ruleset on GitHub is the real barrier. This stops the mistake
// early and says why. It reads the command text, so it does not see a push
// hidden in a script file or a command substitution.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { isAbsolute, join, relative, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";

export const DEFAULT_PROTECTED = ["main", "master", "develop", "staging", "production"];

// Words and operators of a shell command, with quotes and backslashes honored,
// so text inside a commit message is one word and never read as a command.
export function tokenize(command) {
  const out = [];
  let word = null;
  let i = 0;
  const push = () => {
    if (word !== null) out.push({ word });
    word = null;
  };
  while (i < command.length) {
    const c = command[i];
    if (c === "'") {
      const end = command.indexOf("'", i + 1);
      word = (word ?? "") + command.slice(i + 1, end < 0 ? command.length : end);
      i = end < 0 ? command.length : end + 1;
    } else if (c === '"') {
      word = word ?? "";
      i++;
      while (i < command.length && command[i] !== '"') {
        if (command[i] === "\\" && i + 1 < command.length) i++;
        word += command[i++];
      }
      i++;
    } else if (c === "\\" && i + 1 < command.length) {
      if (command[i + 1] !== "\n") word = (word ?? "") + command[i + 1];
      i += 2;
    } else if (c === " " || c === "\t") {
      push();
      i++;
    } else if (c === "\n" || c === ";" || c === "|" || c === "&" || c === "(" || c === ")") {
      push();
      out.push({ op: c });
      i++;
    } else {
      word = (word ?? "") + c;
      i++;
    }
  }
  push();
  return out;
}

// Each simple command as its list of words.
export function simpleCommands(command) {
  const commands = [];
  let current = [];
  for (const token of tokenize(command)) {
    if ("op" in token) {
      if (current.length) commands.push(current);
      current = [];
    } else current.push(token.word);
  }
  if (current.length) commands.push(current);
  return commands;
}

const wrappers = new Set(["command", "env", "sudo", "time", "nohup", "exec", "builtin", "then", "do", "else", "!", "{"]);
const base = (word) => word.split("/").pop();

function unwrap(words) {
  let at = 0;
  while (at < words.length && (/^[A-Za-z_][A-Za-z0-9_]*=/.test(words[at]) || wrappers.has(words[at]))) at++;
  return words.slice(at);
}

const gitValueOptions = new Set(["-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path", "--super-prefix", "--config-env"]);
const pushValueOptions = new Set(["-o", "--push-option", "--repo", "--receive-pack", "--exec"]);

function currentBranch(cwd) {
  try {
    return execFileSync("git", ["symbolic-ref", "--short", "-q", "HEAD"], { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
  } catch {
    return "";
  }
}

function isTag(cwd, name) {
  try {
    execFileSync("git", ["show-ref", "--verify", "--quiet", `refs/tags/${name}`], { cwd, stdio: "ignore" });
  } catch {
    return false;
  }
  try {
    execFileSync("git", ["show-ref", "--verify", "--quiet", `refs/heads/${name}`], { cwd, stdio: "ignore" });
    return false;
  } catch {
    return true;
  }
}

// Why a `git push` (the words after `push`) is blocked, or null.
export function pushProblem(args, { protectedBranches, cwd, branchOf = currentBranch, tagOf = isTag }) {
  const positional = [];
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === "--") {
      positional.push(...args.slice(i + 1));
      break;
    }
    if (arg === "--force" || /^-[a-zA-Z]*f[a-zA-Z]*$/.test(arg)) return "it is a force push. Use --force-with-lease, and only on your own branch";
    if (arg === "--mirror" || arg === "--all" || arg === "--branches") return `${arg} pushes every branch`;
    if (arg === "--tags" || arg === "--follow-tags") return "it pushes tags. release-please cuts tags";
    if (pushValueOptions.has(arg)) i++;
    else if (!arg.startsWith("-")) positional.push(arg);
  }
  const refspecs = positional.slice(1);
  const targets = [];
  for (let i = 0; i < refspecs.length; i++) {
    let spec = refspecs[i];
    if (spec === "tag") return "it pushes a tag. release-please cuts tags";
    if (spec.startsWith("+")) return "a + refspec is a force push";
    if (spec.includes(":")) spec = spec.slice(spec.indexOf(":") + 1);
    if (spec.startsWith("refs/tags/")) return "it pushes a tag. release-please cuts tags";
    targets.push(spec.replace(/^refs\/heads\//, ""));
  }
  if (targets.length === 0) targets.push("HEAD");
  for (const target of targets) {
    const name = target === "HEAD" || target === "@" ? branchOf(cwd) : target;
    if (!name) continue;
    if (protectedBranches.includes(name)) return `it pushes to ${name}, a protected branch. Push a feature branch and open a pull request`;
    if (target !== "HEAD" && target !== "@" && tagOf(cwd, name)) return `${name} is a tag. release-please cuts tags`;
  }
  return null;
}

// .env and .env.<anything> can hold secret values. The three names below are
// committed and hold none.
const envSafe = new Set([".env.example", ".env.schema", ".env.test"]);
export function isSecretEnvFile(path) {
  const name = base(path ?? "");
  return (name === ".env" || name.startsWith(".env.") || name === ".varlock-frozen-env") && !envSafe.has(name);
}

const readers = new Set(["cat", "bat", "head", "tail", "less", "more", "nl", "tac", "strings", "xxd", "od", "base64", "grep", "egrep", "rg", "sed", "awk", "cut", "sort", "source", "."]);
const envMessage = (name) => `${name} can hold secret values, and secret values never go through Claude. Read .env.schema or .env.example for the names, and let the app's own scripts load the values`;

// Why a Bash command is blocked, or null.
export function commandProblem(command, options, depth = 0) {
  for (const raw of simpleCommands(command)) {
    const words = unwrap(raw);
    if (words.length === 0) continue;
    const program = base(words[0]);
    if (depth < 3 && (program === "bash" || program === "sh" || program === "zsh") && words.includes("-c")) {
      const inner = words[words.indexOf("-c") + 1];
      const problem = inner ? commandProblem(inner, options, depth + 1) : null;
      if (problem) return problem;
    }
    if (depth < 3 && program === "eval") {
      const problem = commandProblem(words.slice(1).join(" "), options, depth + 1);
      if (problem) return problem;
    }
    if (program === "gh" && words[1] === "release" && words[2] === "create") return "`gh release create` makes a tag. release-please cuts releases";
    if (readers.has(program)) {
      const file = words.slice(1).find((word) => !word.startsWith("-") && isSecretEnvFile(word));
      if (file) return `\`${program} ${file}\` blocked: ${envMessage(base(file))}`;
    }
    if (program !== "git") continue;
    let at = 1;
    let cwd = options.cwd;
    while (at < words.length && words[at].startsWith("-")) {
      if (words[at] === "-C" && words[at + 1]) cwd = resolve(cwd, words[at + 1]);
      at += gitValueOptions.has(words[at]) ? 2 : 1;
    }
    if (words[at] !== "push") continue;
    const problem = pushProblem(words.slice(at + 1), { ...options, cwd });
    if (problem) return `\`git push\` blocked: ${problem}`;
  }
  return null;
}

export function managedPaths(projectDir) {
  const list = join(projectDir, ".devkit/managed.txt");
  if (!existsSync(list)) return new Set();
  const paths = readFileSync(list, "utf8").split("\n").map((line) => line.trim()).filter(Boolean);
  return new Set([...paths, ".devkit/managed.txt", ".devkit/source.json"]);
}

// Why an edit to this file is blocked, or null.
export function editProblem(filePath, { projectDir, cwd }) {
  if (!filePath) return null;
  const absolute = isAbsolute(filePath) ? filePath : resolve(cwd, filePath);
  const rel = relative(projectDir, absolute).split(sep).join("/");
  if (rel.startsWith("../") || rel === "") return null;
  if (!managedPaths(projectDir).has(rel)) return null;
  const hint = rel === ".claude/settings.json" ? " To add a permission rule for this repo, put it under `claude.permissions` in .devkit.yml." : "";
  return `${rel} is managed by devkit, and the next sync overwrites it. Change it in renaissanceabc/devkit.${hint}`;
}

export function decide(input, { protectedBranches = DEFAULT_PROTECTED, projectDir } = {}) {
  const cwd = input.cwd || process.cwd();
  const tool = input.tool_name;
  const toolInput = input.tool_input ?? {};
  if (tool === "Bash") return typeof toolInput.command === "string" ? commandProblem(toolInput.command, { protectedBranches, cwd }) : null;
  if (tool === "Read") return isSecretEnvFile(toolInput.file_path) ? `Read blocked: ${envMessage(base(toolInput.file_path))}` : null;
  if (tool === "Edit" || tool === "Write" || tool === "MultiEdit" || tool === "NotebookEdit") {
    return editProblem(toolInput.file_path ?? toolInput.notebook_path, { projectDir: projectDir || cwd, cwd });
  }
  return null;
}

function main() {
  const at = process.argv.indexOf("--protected");
  const extra = at > 0 && process.argv[at + 1] ? process.argv[at + 1].split(",").map((name) => name.trim()).filter(Boolean) : [];
  const input = JSON.parse(readFileSync(0, "utf8"));
  const problem = decide(input, {
    protectedBranches: [...new Set([...DEFAULT_PROTECTED, ...extra])],
    projectDir: process.env.CLAUDE_PROJECT_DIR,
  });
  if (problem) {
    process.stderr.write(`devkit guard: ${problem}\n`);
    process.exit(2);
  }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
  try {
    main();
  } catch (error) {
    process.stderr.write(`devkit guard could not run: ${error instanceof Error ? error.message : error}\n`);
    process.exit(1);
  }
}
