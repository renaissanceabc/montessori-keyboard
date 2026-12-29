import { execFileSync, spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";

import { afterAll, expect, test } from "bun:test";

const root = mkdtempSync(join(tmpdir(), "preview-"));
const cwd = join(root, "apps/site");
const script = join(import.meta.dirname, "../scripts/ignore-build.sh");
const env: NodeJS.ProcessEnv = {
  NODE_ENV: "test",
  PATH: process.env.PATH,
  HOME: root,
  GIT_CONFIG_NOSYSTEM: "1",
};
mkdirSync(cwd, { recursive: true });
afterAll(() => rmSync(root, { recursive: true, force: true }));

function git(...args: string[]) {
  return execFileSync("git", args, { cwd: root, env, stdio: "pipe", encoding: "utf8" }).trim();
}

function change(path: string, message = "change") {
  mkdirSync(dirname(join(root, path)), { recursive: true });
  writeFileSync(join(root, path), message);
  git("add", "--", path);
  git("commit", "-qm", message);
  return git("rev-parse", "HEAD");
}

function decide(base: string, overrides: Record<string, string> = {}) {
  return spawnSync("sh", [script], {
    cwd,
    env: {
      ...env,
      VERCEL_ENV: "preview",
      VERCEL_GIT_COMMIT_REF: "feature",
      VERCEL_GIT_COMMIT_SHA: git("rev-parse", "HEAD"),
      VERCEL_GIT_PREVIOUS_SHA: base,
      ...overrides,
    },
  }).status;
}

git("init", "-q");
git("config", "user.name", "Test");
git("config", "user.email", "test@example.org");

test("only ordinary previews with a verified previous deployment can skip", () => {
  const initial = change("apps/site/start.tsx");
  const docs = change("docs/site.md");
  expect(decide(initial)).toBe(0);
  for (const ref of ["", "main", "production", "staging", "release", "release/v1"]) {
    expect(decide(initial, { VERCEL_GIT_COMMIT_REF: ref })).toBe(1);
  }
  for (const name of ["", "production", "custom"]) {
    expect(decide(initial, { VERCEL_ENV: name })).toBe(1);
  }
  expect(decide(initial, { VERCEL_TARGET_ENV: "staging" })).toBe(1);
  expect(decide(initial, { VERCEL_GIT_COMMIT_SHA: initial })).toBe(1);
  for (const base of ["", "HEAD^", initial.slice(0, 8), "a".repeat(40), docs]) {
    expect(decide(base)).toBe(1);
  }
});

test("a docs tip cannot hide a missed site squash or its revert", () => {
  const base = change("README.md");
  const site = change("apps/site/page.tsx", "fix site (#123)");
  change("docs/update.md", "docs (#124)");
  expect(decide(base)).toBe(1);
  expect(decide("")).toBe(1);
  expect(decide("b".repeat(40))).toBe(1);
  expect(decide(site)).toBe(0);
  change("apps/site/page.tsx");
  expect(decide(site)).toBe(1);
});

test("skip non-site changes across commits, build for other inputs", () => {
  const base = change("docs/start.md");
  change("apps/ios/Sources/UI/View.swift");
  change(".github/workflows/ci.yml");
  expect(decide(base)).toBe(0);
  for (const path of [
    "package.json",
    "bun.lock",
    "apps/ios/package.json",
    "bunfig.toml",
    "turbo.json",
    "packages/shared/index.ts",
    "db/migrations/change.sql",
    "apps/site/vercel.json",
    "unknown",
    "docs/a\nfile.md",
  ]) {
    const before = git("rev-parse", "HEAD");
    change(path);
    expect(decide(before), path).toBe(1);
  }
});

test("a failed diff cannot pass even with partial output", () => {
  const before = change("docs/before.md");
  change("docs/after.md");
  writeFileSync(
    join(root, "git"),
    `#!/bin/sh
if [ "$1" = diff ]; then echo README.md; exit 2; fi
exec "${Bun.which("git")}" "$@"
`,
    { mode: 0o755 },
  );
  expect(decide(before, { PATH: `${root}:${env.PATH}` })).toBe(1);
});

test("a previous deployment off the current branch cannot justify a skip", () => {
  const fork = change("docs/fork.md");
  const previous = change("docs/previous.md");
  git("switch", "-q", "-c", "other", fork);
  change("docs/current.md");
  expect(decide(previous)).toBe(1);
});

test("moving a site file into docs still builds", () => {
  const base = change("apps/site/public/page.md");
  mkdirSync(join(root, "docs"), { recursive: true });
  git("mv", "apps/site/public/page.md", "docs/page.md");
  git("commit", "-qm", "move page");
  expect(decide(base)).toBe(1);
});
