// Repo scans for migrate.sh. Reads the schema and the code, never env values.
//
//   scan.mjs schema SCHEMA            NAME<TAB>required<TAB>public<TAB>auditIgnore<TAB>hasValue
//                                     required is all, prod or optional
//   scan.mjs code ROOT PATH...        NAME<TAB>where-read (comma list of package folders)
//   scan.mjs client ROOT PATH...      FILE<TAB>NAME for each "use client" file that reads env directly
//   scan.mjs uses ROOT PKG PATH...    exit 0 when any file imports PKG (for example better-auth)
//   scan.mjs migrate ROOT PATH...     FILE<TAB>NAME<TAB>only|shared for each env var a
//                                     drizzle.config.* reads: only when no other file
//                                     in PATH reads it (FILE<TAB>-<TAB>- when it reads none)
//   scan.mjs add NAME --public --required --schema S --env-test F --e2e F
//                                     add NAME to the schema, .env.test and the e2e env
import {
  existsSync,
  readdirSync,
  readFileSync,
  realpathSync,
  statSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const SKIP_DIR =
  /^(node_modules|\.next|\.turbo|\.vercel|\.git|dist|build|out|coverage|generated|__tests__|e2e)$/u;
const SKIP_FILE = /(\.test\.|\.spec\.|\.d\.ts$)/u;
const SOURCE = /\.(ts|tsx|js|jsx|mjs|cjs|mts|cts)$/u;
// A name ends in a letter or digit, so a prefix in prose (`process.env.NEXT_PUBLIC_…`)
// is not read as a variable.
const READ = [
  /\bprocess\.env\.([A-Z_][A-Z0-9_]*[A-Z0-9])(?![\w])/gu,
  /\bprocess\.env\[\s*["'`]([A-Z_][A-Z0-9_]*)["'`]\s*\]/gu,
  /\bimport\.meta\.env\.([A-Z_][A-Z0-9_]*[A-Z0-9])(?![\w])/gu,
  /\b(?:ENV|env)\.([A-Z][A-Z0-9_]*[A-Z0-9])(?![\w])/gu,
];
// This folder: a repo that vendors the skill's scripts under a scanned path
// would otherwise list the scripts' own settings as variables the app reads.
const SELF = realpathSync(path.dirname(fileURLToPath(import.meta.url)));
const DIRECT = [READ[0], READ[1], READ[2]];

function* files(dir) {
  if (!existsSync(dir)) {
    return;
  }
  if (statSync(dir).isFile()) {
    yield dir;
    return;
  }
  if (realpathSync(dir) === SELF) {
    return;
  }
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    if (entry.isDirectory()) {
      if (!SKIP_DIR.test(entry.name)) {
        yield* files(path.join(dir, entry.name));
      }
    } else if (SOURCE.test(entry.name) && !SKIP_FILE.test(entry.name)) {
      yield path.join(dir, entry.name);
    }
  }
}

function packageOf(root, file) {
  const parts = path.relative(root, file).split("/");
  return ["apps", "packages", "services", "libs"].includes(parts[0]) &&
    parts.length > 2
    ? `${parts[0]}/${parts[1]}`
    : parts[0];
}

function schema(file) {
  const text = readFileSync(file, "utf-8");
  const header = text.split(/^# ---\s*$/mu)[0];
  const defaultPublic = /@defaultSensitive=false/u.test(header);
  const defaultRequired = /@defaultRequired=true/u.test(header);
  // @auditIgnoreKeys(A, B): read by code but not app config (one-off scripts).
  for (const m of header.matchAll(/@auditIgnoreKeys\(([^)]*)\)/gu)) {
    for (const name of m[1]
      .split(",")
      .map((n) => n.trim())
      .filter(Boolean)) {
      process.stdout.write(
        `${[name, "ignored", "no", "yes", "no"].join("\t")}\n`
      );
    }
  }
  const body = text.includes("# ---")
    ? text.slice(text.search(/^# ---\s*$/mu))
    : text;
  let decorators = "";
  for (const line of body.split("\n")) {
    if (line.startsWith("#")) {
      decorators += ` ${line}`;
      continue;
    }
    const m = /^([A-Za-z_][A-Za-z0-9_]*)=(.*)$/u.exec(line);
    if (m) {
      let required = defaultRequired ? "all" : "optional";
      if (/@required=forEnv\(\s*production\s*\)/u.test(decorators)) {
        required = "prod";
      } else if (/@required(\s|$)/u.test(decorators)) {
        required = "all";
      } else if (/@optional(\s|$)/u.test(decorators)) {
        required = "optional";
      }
      const isPublic =
        /@public(\s|$)/u.test(decorators) ||
        (defaultPublic && !/@sensitive/u.test(decorators));
      const auditIgnore = /@auditIgnore(\s|$)/u.test(decorators);
      process.stdout.write(
        `${[m[1], required, isPublic ? "yes" : "no", auditIgnore ? "yes" : "no", m[2].trim() ? "yes" : "no"].join("\t")}\n`
      );
    }
    decorators = "";
  }
}

function code(root, paths) {
  const where = new Map();
  for (const p of paths) {
    for (const file of files(path.join(root, p))) {
      const text = readFileSync(file, "utf-8");
      for (const re of READ) {
        for (const m of text.matchAll(re)) {
          if (!where.has(m[1])) {
            where.set(m[1], new Set());
          }
          where.get(m[1]).add(packageOf(root, file));
        }
      }
    }
  }
  for (const name of [...where.keys()].sort()) {
    process.stdout.write(`${name}\t${[...where.get(name)].sort().join(",")}\n`);
  }
}

function client(root, paths) {
  for (const p of paths) {
    for (const file of files(path.join(root, p))) {
      const text = readFileSync(file, "utf-8");
      if (!/^\s*["']use client["']/mu.test(text.slice(0, 400))) {
        continue;
      }
      const names = new Set();
      for (const re of DIRECT) {
        for (const m of text.matchAll(re)) {
          names.add(m[1]);
        }
      }
      for (const name of [...names].sort()) {
        if (name !== "NODE_ENV") {
          process.stdout.write(`${path.relative(root, file)}\t${name}\n`);
        }
      }
    }
  }
}

const DRIZZLE_CONFIG = /^drizzle\.config\.[cm]?[jt]s$/u;
function readsIn(text) {
  const names = new Set();
  for (const re of READ) {
    for (const m of text.matchAll(re)) {
      names.add(m[1]);
    }
  }
  return names;
}
function migrate(root, paths) {
  const configs = [];
  const elsewhere = new Set();
  for (const p of paths) {
    for (const file of files(path.join(root, p))) {
      const names = readsIn(readFileSync(file, "utf-8"));
      if (DRIZZLE_CONFIG.test(path.basename(file))) {
        configs.push([path.relative(root, file), names]);
      } else {
        for (const n of names) {
          elsewhere.add(n);
        }
      }
    }
  }
  for (const [file, names] of configs) {
    if (names.size === 0) {
      process.stdout.write(`${file}\t-\t-\n`);
    }
    for (const n of [...names].sort()) {
      process.stdout.write(
        `${file}\t${n}\t${elsewhere.has(n) ? "shared" : "only"}\n`
      );
    }
  }
}

function uses(root, pkg, paths) {
  const re = new RegExp(
    `from\\s+["']${pkg.replaceAll(/[.*+?^${}()|[\]\\/]/gu, "\\$&")}(/[^"']*)?["']`,
    "u"
  );
  for (const p of paths) {
    for (const file of files(path.join(root, p))) {
      if (re.test(readFileSync(file, "utf-8"))) {
        return 0;
      }
    }
  }
  return 1;
}

function placeholder(name, isPublic) {
  if (name.endsWith("_URL")) {
    return `https://placeholder.invalid/${name}`;
  }
  if (name === "BETTER_AUTH_SECRETS") {
    return "1:placeholder_BETTER_AUTH_SECRETS_000000000";
  }
  const base = `placeholder_${name}`;
  return isPublic ? base : base.padEnd(40, "0");
}

function add(args) {
  const name = args[0];
  const flag = (f) => args.includes(f);
  const opt = (f) => {
    const i = args.indexOf(f);
    return i === -1 ? "" : args[i + 1];
  };
  if (!/^[A-Z][A-Z0-9_]*$/u.test(name ?? "")) {
    process.stderr.write("add: NAME must be UPPER_SNAKE_CASE\n");
    return 2;
  }
  const isPublic = flag("--public");
  const required = flag("--required");
  const dryRun = flag("--dry-run");
  const results = [];
  const touch = (label, file, has, edit) => {
    if (!file || !existsSync(file)) {
      results.push([
        "skip",
        label,
        file ? `${file} not found` : "not configured",
      ]);
      return;
    }
    const text = readFileSync(file, "utf-8");
    if (has(text)) {
      results.push(["ok", label, `${file} already has ${name}`]);
      return;
    }
    if (!dryRun) {
      writeFileSync(file, edit(text));
    }
    results.push([dryRun ? "would-add" : "added", label, file]);
  };
  const decorators = [isPublic ? "@public" : "", required ? "@required" : ""]
    .filter(Boolean)
    .join(" ");
  touch(
    "schema",
    opt("--schema"),
    (t) => new RegExp(`^${name}=`, "mu").test(t),
    (t) =>
      `${t.replace(/\n*$/u, "\n")}\n${decorators ? `# ${decorators}\n` : ""}${name}=\n`
  );
  touch(
    "env-test",
    opt("--env-test"),
    (t) => new RegExp(`^${name}=`, "mu").test(t),
    (t) => `${t.replace(/\n*$/u, "\n")}${name}=${placeholder(name, isPublic)}\n`
  );
  touch(
    "e2e-env",
    opt("--e2e"),
    (t) => new RegExp(`\\b${name}\\s*:`, "u").test(t),
    (t) => {
      const anchor = /(export const appEnv\s*=\s*\{\n)/u;
      if (!anchor.test(t)) {
        throw new Error(
          "e2e env file has no `export const appEnv = {` to add to"
        );
      }
      return t.replace(
        anchor,
        `$1  ${name}: "e2e-${name.toLowerCase().replaceAll("_", "-")}",\n`
      );
    }
  );
  for (const [status, label, detail] of results) {
    process.stdout.write(`${status.padEnd(10)}${label.padEnd(10)}${detail}\n`);
  }
  return 0;
}

const [mode, ...args] = process.argv.slice(2);
let code_ = 0;
if (mode === "schema") {
  schema(args[0]);
} else if (mode === "code") {
  code(args[0], args.slice(1));
} else if (mode === "client") {
  client(args[0], args.slice(1));
} else if (mode === "migrate") {
  migrate(args[0], args.slice(1));
} else if (mode === "uses") {
  code_ = uses(args[0], args[1], args.slice(2));
} else if (mode === "add") {
  code_ = add(args);
} else {
  process.stderr.write(
    "usage: scan.mjs schema|code|client|migrate|uses|add ...\n"
  );
  code_ = 2;
}
process.exit(code_);
