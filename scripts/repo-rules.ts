/**
 * Repo rules that used to live only as prose in AGENTS.md and apps/site/AGENTS.md (ENG-3271), for
 * the site and for copy anywhere. Plain Bun with no dependencies, so it runs in cloud sessions too.
 * `bun run lint` runs it.
 *
 *   bun scripts/repo-rules.ts
 *
 * Each rule names the fix in its message.
 */
import { readFileSync } from "node:fs";
import { join } from "node:path";

type Finding = { file: string; line: number; rule: string; message: string };

const root = join(import.meta.dirname, "..");
const read = (path: string) => readFileSync(join(root, path), "utf8");
const scan = (pattern: string) =>
  [...new Bun.Glob(pattern).scanSync({ cwd: root })]
    .filter((path) => !path.includes("/node_modules/") && !path.includes("/.next/"))
    .toSorted();

/** The site's own source: pages, components and data. Stageshow is vendored (MIT, Benji Taylor). */
const siteSource = [
  ...scan("apps/site/{app,components,lib}/**/*.{ts,tsx}"),
  "apps/site/site.config.ts",
].filter((path) => !path.startsWith("apps/site/components/stageshow/"));

/** Words a child or grown-up reads: the site and the app. */
const copySource = [...siteSource, ...scan("apps/ios/Sources/**/*.swift")];

const findings: Finding[] = [];

function eachLine(
  files: string[],
  rule: string,
  test: (line: string) => boolean,
  message: string,
): void {
  for (const file of files) {
    read(file)
      .split("\n")
      .forEach((line, index) => {
        if (test(line)) findings.push({ file, line: index + 1, rule, message });
      });
  }
}

// The app is a $1.99 paid download (apps/ios/README.md › Price). "Free of charge" is the trap;
// "free of bugs" and the like are fine.
eachLine(
  copySource,
  "price",
  (line) => /\bfree\b(?!\s+of\b)/i.test(line) || /\bfree of charge\b/i.test(line),
  'the app is a paid download, so copy never calls it free: say "open source" instead',
);

// Site copy is short, plain and warm, with no em dashes.
eachLine(
  siteSource,
  "dash",
  (line) => line.includes("—"),
  "an em dash: rewrite the sentence with a comma, a colon or a full stop",
);

// Nothing from another host: fonts come from npm packages through next/font/local.
eachLine(
  siteSource,
  "offsite",
  (line) =>
    /from\s+["']next\/font\/google["']/.test(line) ||
    /\bsrc=\{?["'`]https?:\/\//.test(line) ||
    /\bfetch\(\s*["'`]https?:\/\//.test(line),
  "the site loads nothing from another host: serve the file from apps/site/public or an npm package (fonts through next/font/local)",
);

// The CSP allows only the site itself, so a request to another host fails in the browser anyway.
const vercel = JSON.parse(read("apps/site/vercel.json")) as {
  headers?: { headers: { key: string; value: string }[] }[];
};
const csp = vercel.headers
  ?.flatMap((entry) => entry.headers)
  .find((header) => header.key === "Content-Security-Policy")?.value;
const allowedSources = new Set(["'self'", "'none'", "'unsafe-inline'", "data:"]);
if (!csp) {
  findings.push({
    file: "apps/site/vercel.json",
    line: 1,
    rule: "csp",
    message: "no Content-Security-Policy header: the site sends one that allows only itself",
  });
} else {
  for (const directive of csp.split(";").map((part) => part.trim().split(/\s+/))) {
    const [name, ...sources] = directive;
    const other = sources.filter((source) => !allowedSources.has(source));
    if (name && name !== "upgrade-insecure-requests" && other.length > 0) {
      findings.push({
        file: "apps/site/vercel.json",
        line: 1,
        rule: "csp",
        message: `the CSP's ${name} allows ${other.join(" ")}: the site asks no other host for anything. Serve it from the site, and say so on the privacy page if that ever changes`,
      });
    }
  }
}

// Static only: `next build` writes plain HTML to out/.
if (!/output:\s*"export"/.test(read("apps/site/next.config.ts"))) {
  findings.push({
    file: "apps/site/next.config.ts",
    line: 1,
    rule: "static",
    message: 'the site is a static export: keep `output: "export"`',
  });
}
for (const file of scan("apps/site/app/**/route.{ts,tsx,js}")) {
  findings.push({
    file,
    line: 1,
    rule: "static",
    message:
      "a route handler needs a server, and the site is a static export: build the response at build time",
  });
}
eachLine(
  siteSource,
  "static",
  (line) => /^\s*["']use server["']/.test(line),
  "a server action needs a server, and the site is a static export",
);

// The icon is maple only: one icon in light and dark mode, with no dark or tinted variant.
const iconSet = "apps/ios/Sources/App/Assets.xcassets/AppIcon.appiconset/Contents.json";
const icons = JSON.parse(read(iconSet)) as { images: { appearances?: unknown[] }[] };
if (icons.images.length !== 1 || icons.images.some((image) => image.appearances)) {
  findings.push({
    file: iconSet,
    line: 1,
    rule: "icon",
    message:
      "the app icon is maple only, one image for light and dark mode, with no dark or tinted variant (scripts/icons.py draws it)",
  });
}

for (const f of findings) console.error(`${f.file}:${f.line}: [${f.rule}] ${f.message}`);
if (findings.length > 0) {
  console.error(`\nrepo-rules: ${findings.length} finding(s).`);
  process.exit(1);
}
