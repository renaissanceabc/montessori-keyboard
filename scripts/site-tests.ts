import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";

// Invalid UTF-8 must fall back rather than compare as replacement characters.
const decoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });
const git = (...args: string[]) => decoder.decode(execFileSync("git", args));

async function onlyProse(base: string, diff: string) {
  // A single regular-file edit. Never interpret comments inside code or in
  // app and Swift sources, which the font and parity tests scan as text.
  const [mode, file, end, ...others] = diff.split("\0");
  if (
    !/^:100644 100644 [a-f0-9]+ [a-f0-9]+ M$/.test(mode ?? "") ||
    !file ||
    !/^apps\/site\/test\/[a-z0-9-]+\.test\.tsx?$/.test(file) ||
    end !== "" ||
    others.length
  )
    return false;

  const { onlyProse: compare } = await import("../apps/site/scripts/test-prose");
  return compare(file, git("show", `${base}:${file}`), decoder.decode(readFileSync(file)));
}

async function select(base: string | undefined) {
  if (!base) return "full";
  try {
    git("merge-base", "--is-ancestor", base, "HEAD");
    if (git("ls-files", "--others", "--exclude-standard", "-z")) return "full";
    const diff = git("diff", "--raw", "--no-renames", "-z", base);
    if (await onlyProse(base, diff)) return "prose";
    // Root inputs (including scripts/site-font.py) and unknown paths run everything.
    git(
      "diff",
      "--quiet",
      "--no-renames",
      base,
      "--",
      ".",
      ":!apps/site",
      ":!apps/ios",
      ":!docs",
      ":!*.md",
    );
    return "affected";
  } catch {
    return "full";
  }
}

const base = process.argv[2];
const selection = await select(base);
console.log(`Site tests: ${selection}`);
if (selection === "prose") process.exit(0);
const args = ["bun", "run", "test", "--cache=local:rw", "--concurrency=1"];
if (selection === "affected") {
  process.env.TURBO_SCM_BASE = base;
  if (process.env.GITHUB_ACTIONS === "true") process.env.TURBO_SCM_HEAD = "HEAD";
  else delete process.env.TURBO_SCM_HEAD;
  args.push("--affected");
}
const result = Bun.spawnSync([...args, "--", "--max-concurrency=4"], {
  stdout: "inherit",
  stderr: "inherit",
});
process.exit(result.exitCode);
