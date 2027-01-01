import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";

// Preserve bytes when comparing source and NUL-delimited paths.
const git = (...args: string[]) => execFileSync("git", args).toString("latin1");

function onlyProse(base: string, diff: string) {
  // A single regular-file edit. Never interpret comments inside code or in
  // app and Swift sources, which the font and parity tests scan as text.
  const [mode, file, end, ...others] = diff.split("\0");
  if (
    !/^:100644 100644 [a-f0-9]+ [a-f0-9]+ M$/.test(mode ?? "") ||
    file !== "apps/site/test/keyboard.test.ts" ||
    end !== "" ||
    others.length
  )
    return false;

  const before = git("show", `${base}:${file}`);
  const after = readFileSync(file, "latin1");
  // Replace one plain sentence before the first import. Adding or removing
  // lines, directives, examples and changes to the body all run tests.
  const header = /^\/\/ [A-Z][a-z]+(?: [a-z]+)+\.\n(?=import )/;
  return (
    header.test(before) &&
    header.test(after) &&
    before.replace(header, "") === after.replace(header, "")
  );
}

function select(base: string | undefined) {
  if (!base) return "full";
  try {
    git("merge-base", "--is-ancestor", base, "HEAD");
    if (git("ls-files", "--others", "--exclude-standard", "-z")) return "full";
    const diff = git("diff", "--raw", "--no-renames", "-z", base);
    if (onlyProse(base, diff)) return "prose";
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
const selection = select(base);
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
