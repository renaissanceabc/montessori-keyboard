/**
 * A feature that changes the app or the keyboard updates its page in docs/features/ in the same
 * branch (AGENTS.md › Product). #3 (Allo), #13 (Dynamic Type) and #23 (the price) changed the app's
 * Swift as `feat` with no docs/features change. The pre-push hook runs this over the branch.
 *
 *   bun scripts/feature-docs.ts [base] [head]     (defaults: origin/develop, HEAD)
 *
 * When a feature truly changes nothing a feature page says, put this trailer in a commit body,
 * with the reason: `Docs: none, <reason>`.
 */
import { execFileSync } from "node:child_process";

const [base = "origin/develop", head = "HEAD"] = process.argv.slice(2);
const git = (...args: string[]) => execFileSync("git", args, { encoding: "utf8" }).trim();

let from: string;
try {
  from = git("merge-base", base, head);
} catch {
  console.log(`feature-docs: no ${base} to compare with, skipping (git fetch origin develop)`);
  process.exit(0);
}

const range = `${from}..${head}`;
const subjects = git("log", "--format=%s", range).split("\n").filter(Boolean);
const bodies = git("log", "--format=%B", range);
const files = git("diff", "--name-only", range).split("\n").filter(Boolean);

const feature = subjects.some((subject) => /^feat(\(.+\))?!?:/.test(subject));
const swift = files.filter((file) => /^apps\/ios\/Sources\/.+\.swift$/.test(file));
const docs = files.some((file) => file.startsWith("docs/features/"));
const skipped = /^Docs: none, \S/m.test(bodies);

if (feature && swift.length > 0 && !docs && !skipped) {
  console.error(
    [
      `feature-docs: a feat commit changes ${swift.length} Swift file(s) under apps/ios/Sources, but nothing in docs/features/.`,
      "Update the feature's page (docs/features/keyboard.md or companion-app.md) in this branch.",
      "If no page describes what changed, add `Docs: none, <reason>` to a commit body.",
    ].join("\n"),
  );
  process.exit(1);
}
