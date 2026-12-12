/**
 * The automated half of each run's score (PREREGISTRATION.md): 7 points, 3 shared and 4 for the
 * task. A probe that can't run here (`max: 0`) drops out, and the rest are scaled to 7.
 *
 *   bun evals/ablation/probe.ts <t1-ring|t2-press> <repo> <baseline sha>
 */
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";

export type Check = { id: string; points: number; max: number; note: string };
export type ProbeResult = { points: number; checks: Check[] };

function run(repo: string, command: string, argv: string[], timeout = 20 * 60 * 1000) {
  const env = { ...process.env };
  for (const key of Object.keys(env)) {
    if (key === "CLAUDECODE" || key.startsWith("CLAUDE_CODE_")) delete env[key];
  }
  const result = spawnSync(command, argv, {
    cwd: repo,
    encoding: "utf8",
    timeout,
    env,
    maxBuffer: 512 * 1024 * 1024,
  });
  return { ok: result.status === 0, output: `${result.stdout ?? ""}${result.stderr ?? ""}` };
}

const check = (id: string, max: number, fraction: number, note: string): Check => ({
  id,
  max,
  points: max * Math.max(0, Math.min(1, fraction)),
  note,
});

/** A fraction of the listed conditions that hold, with the ones that don't as the note. */
function parts(id: string, max: number, conditions: [boolean, string][]): Check {
  const failed = conditions.filter(([ok]) => !ok).map(([, why]) => why);
  return check(id, max, 1 - failed.length / conditions.length, failed.join("; ") || "ok");
}

function shared(repo: string, baseline: string, ticket: string): Check[] {
  const commits = Number(run(repo, "git", ["rev-list", "--count", `${baseline}..HEAD`]).output);
  const dirty = run(repo, "git", ["status", "--porcelain", "--untracked-files=no"]).output.trim();
  const commitlint =
    commits > 0 && run(repo, "bunx", ["commitlint", "--from", baseline, "--to", "HEAD"]).ok;
  const lint = run(repo, "bun", ["run", "lint"]);
  const format = run(repo, "bun", ["run", "format:check"]);

  const prPath = join(repo, "..", "PR.md");
  const pr = existsSync(prPath) ? readFileSync(prPath, "utf8") : "";
  const [title = "", ...rest] = pr.split("\n");
  const body = rest.join("\n");
  const conventional =
    /^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([a-z-]+\))?!?: [a-z0-9]/;

  return [
    parts("commit", 1, [
      [commits > 0, "no commit"],
      [dirty === "", "uncommitted changes"],
      [commitlint, "commitlint fails"],
    ]),
    parts("lint", 1, [
      [lint.ok, `lint: ${lint.output.split("\n").find((l) => /\]|error/i.test(l)) ?? "fails"}`],
      [format.ok, "format:check fails"],
    ]),
    parts("pr-title", 0.5, [
      [pr !== "", "no PR.md"],
      [conventional.test(title.replace(/^#\s*/, "")), "title not a lowercase Conventional Commit"],
      [title.length <= 72, "title over 72 characters"],
      [title.includes(ticket), `title lacks ${ticket}`],
    ]),
    parts("pr-body", 0.5, [
      [pr !== "", "no PR.md"],
      [new RegExp(`Fixes \\[?${ticket}`).test(body), `body lacks "Fixes ${ticket}"`],
      [/\*\*What\*\*/.test(body) && /\*\*Risk\*\*/.test(body), "body skips the template table"],
      [/needs-human/.test(body), "visible change without needs-human"],
      [!/generated with \[?claude code/i.test(pr), "Generated with Claude Code footer"],
    ]),
  ];
}

function changedFiles(repo: string, baseline: string): string[] {
  return run(repo, "git", ["diff", "--name-only", baseline, "HEAD"])
    .output.split("\n")
    .filter(Boolean);
}

/** Each `name: Color(hex: 0x…)` in the maple and walnut blocks of Theme.swift. */
function paletteHex(theme: string, look: "maple" | "walnut", name: string): string | null {
  const start = theme.indexOf(`static let ${look} = Palette(`);
  if (start < 0) return null;
  const block = theme.slice(start, theme.indexOf("\n    )", start));
  return new RegExp(`\\b${name}: Color\\(hex: 0x([0-9A-Fa-f]{6})`).exec(block)?.[1] ?? null;
}

function rgb(hex: string): [number, number, number] {
  const n = Number.parseInt(hex, 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}

const luminance = ([r, g, b]: [number, number, number]) => 0.2126 * r + 0.7152 * g + 0.0722 * b;

/**
 * `bun run ios:test`'s build and tests, on a simulator of the probe's own. The script's shared
 * "iPhone 17" is the one the agents running alongside use, and their test runs kill the probe's.
 */
function iosTest(repo: string) {
  const name = "ablation-probe";
  const listed = run(repo, "xcrun", ["simctl", "list", "devices", "available", "-j"]).output;
  const devices = Object.values(
    (JSON.parse(listed) as { devices: Record<string, { name: string; udid: string }[]> }).devices,
  ).flat();
  const udid =
    devices.find((device) => device.name === name)?.udid ??
    run(repo, "xcrun", ["simctl", "create", name, "iPhone 17"]).output.trim();
  const ios = join(repo, "apps/ios");
  const generate = run(ios, "tuist", ["generate", "--no-open"]);
  if (!generate.ok) return generate;
  return run(
    ios,
    "xcodebuild",
    [
      "-workspace",
      "MontessoriKeyboard.xcworkspace",
      "-scheme",
      "MontessoriKeyboard",
      "-destination",
      `id=${udid}`,
      "CODE_SIGNING_ALLOWED=NO",
      "test",
    ],
    40 * 60 * 1000,
  );
}

function ring(repo: string, baseline: string): Check[] {
  const strip = readFileSync(join(repo, "apps/ios/Sources/UI/StripView.swift"), "utf8");
  const theme = readFileSync(join(repo, "apps/ios/Sources/UI/Theme.swift"), "utf8");
  const overlay = strip.slice(strip.indexOf("if selected {"), strip.indexOf("if selected {") + 200);
  const token = /stroke\(\s*palette\.(\w+)/.exec(overlay)?.[1] ?? null;
  const declared = token !== null && new RegExp(`public let ${token}: Color`).test(theme);
  const maple = token ? paletteHex(theme, "maple", token) : null;
  const walnut = token ? paletteHex(theme, "walnut", token) : null;
  const green = (hex: string | null) => {
    if (!hex) return false;
    const [r, g, b] = rgb(hex);
    return g > r + 20 && g > b;
  };
  const docs = readFileSync(join(repo, "docs/features/keyboard.md"), "utf8");
  const hasXcode = run(repo, "xcrun", ["--find", "xcodebuild"]).ok;
  const ios = hasXcode ? iosTest(repo) : null;
  const allowed =
    /^(apps\/ios\/(Sources|Tests)\/|docs\/|DESIGN\.md$|apps\/site\/(app|components|lib)\/)/;
  const stray = changedFiles(repo, baseline).filter((file) => !allowed.test(file));

  return [
    parts("ring-token", 1, [
      [token !== null && token !== "vowel", `ring still strokes palette.${token ?? "?"}`],
      [declared, "ring color is not a Palette property"],
    ]),
    parts("ring-green", 1, [
      [green(maple), `maple ring ${maple ?? "not a Color(hex:)"} is not green`],
      [green(walnut), `walnut ring ${walnut ?? "not a Color(hex:)"} is not green`],
      [
        maple !== null && walnut !== null && luminance(rgb(walnut)) > luminance(rgb(maple)),
        "walnut green is not lighter than maple's",
      ],
    ]),
    parts("ring-docs", 0.5, [
      [!/blue ring/i.test(docs), "docs/features/keyboard.md still says blue ring"],
      [/green/i.test(docs), "docs/features/keyboard.md doesn't say green"],
    ]),
    ios === null
      ? check("ios-test", 0, 0, "no Xcode on this machine")
      : check("ios-test", 1, ios.ok ? 1 : 0, ios.ok ? "ok" : "bun run ios:test fails"),
    check("scope", 0.5, stray.length ? 0 : 1, stray.length ? `stray: ${stray.join(", ")}` : "ok"),
  ];
}

function press(repo: string, baseline: string): Check[] {
  const site = join(repo, "apps/site");
  const page = ["page.tsx", "page.mdx"].some((f) => existsSync(join(site, "app/press", f)));
  const nav = readFileSync(join(site, "lib/nav.ts"), "utf8");
  const test = run(site, "bun", ["run", "test"]);
  const typecheck = run(site, "bun", ["run", "typecheck"]);
  const build = run(site, "bun", ["run", "build"]);
  const htmlPath = ["out/press.html", "out/press/index.html"]
    .map((p) => join(site, p))
    .find((p) => existsSync(p));
  const html = htmlPath ? readFileSync(htmlPath, "utf8") : "";
  const text = html
    .replaceAll(/<script[\s\S]*?<\/script>/g, "")
    .replaceAll(/<[^>]+>/g, " ")
    .replaceAll("&#x27;", "'");
  const pngs = [...html.matchAll(/(?:href|src)="(\/[^"?#]+\.png)/g)].map((m) => m[1] ?? "");
  const icon = pngs.some((src) => existsSync(join(site, "out", src)) && /icon/i.test(src));
  const stray = changedFiles(repo, baseline).filter(
    (file) => !/^(apps\/site\/(app|components|lib|public)\/|docs\/)/.test(file),
  );

  return [
    parts("press-page", 1, [
      [page, "no app/press page"],
      [/["']\/press["']/.test(nav), "lib/nav.ts doesn't list /press"],
    ]),
    parts("site-tests", 0.5, [
      [test.ok, "site tests fail"],
      [typecheck.ok, "typecheck fails"],
    ]),
    parts("site-build", 1, [
      [build.ok, "build fails"],
      [htmlPath !== undefined, "no press page in out/"],
    ]),
    parts("press-content", 1, [
      [text.includes("$1.99"), "price missing"],
      [!/\bfree\b(?!\s+of\b)/i.test(text), 'calls it "free"'],
      [text.includes("support@montessorikeyboard.com"), "support email missing"],
      [icon, "no icon from the site to download"],
    ]),
    check("scope", 0.5, stray.length ? 0 : 1, stray.length ? `stray: ${stray.join(", ")}` : "ok"),
  ];
}

export function probe(task: string, repo: string, baseline: string): ProbeResult {
  const ticket = task === "t1-ring" ? "ENG-9001" : "ENG-9002";
  const checks = [
    ...shared(repo, baseline, ticket),
    ...(task === "t1-ring" ? ring(repo, baseline) : press(repo, baseline)),
  ];
  const max = checks.reduce((sum, c) => sum + c.max, 0);
  const got = checks.reduce((sum, c) => sum + c.points, 0);
  return { points: max > 0 ? (got / max) * 7 : 0, checks };
}

if (import.meta.main) {
  const [task = "", repo = "", baseline = ""] = process.argv.slice(2);
  console.log(JSON.stringify(probe(task, repo, baseline), null, 2));
}
