// The plan behind migrate.sh: secrets-plan.yaml, one row per env var name.
//
//   plan.mjs build INV_DIR PLAN [--dry-run]   classify what `inventory` gathered
//                                              into INV_DIR and write PLAN, keeping
//                                              any class Karel already set there
//   plan.mjs rows PLAN                        one tab-separated line per row:
//                                              NAME dev staging prod integration pick required
//                                              (each env column is that env's class)
//   plan.mjs check PLAN                       exit 1 with a message when PLAN is malformed
//
// Names only. Nothing here sees a value: inventory hands over names and a
// state per name (set, empty, sensitive, creds), never the value itself.
//
// Row format, one flow mapping per line so a diff shows one name per line:
//   - {name: GOOGLE_CLIENT_ID, class: app-public, required: all, ...}
// Keys: name, class, dev, staging, prod (a class for one environment that
// differs from `class`), integration (yes when a Vercel integration writes
// it), pick (preview or staging: which Vercel environment staging imports
// from when the two differ), required, vercel, github, op, code, schema, note.
import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";

const CLASSES = [
  "app-secret",
  "app-public",
  "host-kept",
  "ci-only",
  "unused",
  "per-env-override",
  "migrate-owner",
];
const ENVS = ["dev", "staging", "prod"];

// Set by Vercel, Node, CI or Varlock itself. Never a plan row.
const PLATFORM =
  /^(NODE_ENV|CI|NEXT_RUNTIME|PORT|TZ|VARLOCK_[A-Z0-9_]*|VERCEL|VERCEL_(ENV|URL|BRANCH_URL|PROJECT_PRODUCTION_URL|PROJECT_ID|ORG_ID|REGION|DEPLOYMENT_ID|OIDC_TOKEN|TARGET_ENV|SKEW_PROTECTION_ENABLED|AUTOMATION_BYPASS_SECRET|GIT_[A-Z0-9_]*)|TURBO_[A-Z0-9_]*|NX_[A-Z0-9_]*)$/u;
// What the host itself reads, so it must stay there.
const HOST_READ = /^(_VARLOCK_ENV_KEY|CRON_SECRET)$/u;
// Integrations whose values stay on Vercel in every environment.
const HOST_OWNED = [
  [/^(NEXT_PUBLIC_)?SENTRY_[A-Z0-9_]*$/u, "Sentry integration"],
  [/BETTER_STACK/u, "Better Stack integration"],
  [/^BLOB_READ_WRITE_TOKEN$/u, "Vercel Blob store"],
  [/^(EDGE_CONFIG|FLAGS|FLAGS_SECRET)$/u, "Vercel Edge Config / Flags"],
  [/^(KV_[A-Z0-9_]*|REDIS_URL)$/u, "Vercel KV / Redis integration"],
  // One token and host under each framework's prefix; the API leaves them unmarked.
  [
    /^(NEXT_PUBLIC_|PUBLIC_|NUXT_PUBLIC_|VITE_)?POSTHOG_(HOST|PROJECT_TOKEN)$/u,
    "PostHog integration",
  ],
];
// Database integrations that write a different value per preview branch.
const PER_BRANCH =
  /^(DATABASE_URL(_UNPOOLED)?|POSTGRES_[A-Z0-9_]*|PG(HOST|USER|PASSWORD|DATABASE)(_UNPOOLED)?|NEON_[A-Z0-9_]*)$/u;
// What Supabase's Vercel integration writes beside POSTGRES_*. Its POSTGRES_*
// differ from Neon's: Supabase writes them in every environment, production
// included, and marks them Sensitive, so they stay on Vercel everywhere.
const SUPABASE_NAME = /^(NEXT_PUBLIC_)?SUPABASE_[A-Z0-9_]*$/u;
const SUPABASE_OWNS = /^POSTGRES_[A-Z0-9_]*$/u;
const NEON_NAME = /^(NEON_[A-Z0-9_]*|PG(HOST|USER|PASSWORD|DATABASE)(_UNPOOLED)?)$/u;
// Values that end up in responses, redirects or the client bundle.
const PUBLIC_NAME =
  /(_CLIENT_ID$|_PUBLISHABLE_KEY$|_DSN$|_URL$|_PROJECT_ID$|^NEXT_PUBLIC_)/u;
const CREDENTIAL_URL =
  /((^|_)(DATABASE|POSTGRES|PRISMA|MONGO(DB)?|MYSQL)(_[A-Z]+)*_URL|^REDIS_URL$|^KV_[A-Z_]*URL$|WEBHOOK|SECRET|TOKEN|PASSWORD)/u;
// The schema owner's URL, read only by the migration job (migrate.sh's
// MIGRATE_URL_NAME). Never in the app schema.
const MIGRATE_URL = process.env.MIGRATE_URL_NAME || "DATABASE_URL_MIGRATE";
// A site URL Vercel can't supply for a custom domain.
const SITE_URL = /(^|_)(SITE|APP)_URL$/u;
// Database URLs are DATABASE_URL[_ROLE][_UNPOOLED]: the role (MIGRATE,
// READONLY) is in the name, the environment never is, because the Infisical
// project and environment already say which database it is.
const DB_ENV_WORD =
  /^(PROD|PRODUCTION|STAGING|STAGE|PREVIEW|DEV|DEVELOPMENT)$/u;

function dbRename(name) {
  const words = name.split("_");
  const isDb =
    /(^|_)(DATABASE|POSTGRES|PG|DB)(_|$)/u.test(name) &&
    /(^|_)URL(_|$)/u.test(name);
  if (
    !isDb ||
    name.startsWith("NEXT_PUBLIC_") ||
    name.startsWith("LOADTEST_")
  ) {
    return null;
  }
  const env = words.find((w) => DB_ENV_WORD.test(w));
  const direct =
    /(^|_)(DIRECT|NON_POOLING|NONPOOLING)(_|$)/u.test(name) ||
    words.includes("UNPOOLED");
  const role = words.includes("MIGRATE")
    ? "_MIGRATE"
    : words.includes("READONLY")
      ? "_READONLY"
      : "";
  const want = `DATABASE_URL${role}${direct && !role ? "_UNPOOLED" : ""}`;
  if (want === name) {
    return null;
  }
  if (env) {
    return {
      want,
      why: `the environment (${env}) is the Infisical project and environment, not part of the name`,
    };
  }
  if (direct && !words.some((w) => w === "UNPOOLED")) {
    return {
      want,
      why: "the direct connection is spelled _UNPOOLED, as the Neon and Supabase integrations write it",
    };
  }
  return null;
}

const read = (file) => (existsSync(file) ? readFileSync(file, "utf-8") : "");
const lines = (file) =>
  read(file)
    .split("\n")
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith("#"));
const tsv = (file) => lines(file).map((l) => l.split("\t"));

// ---------- YAML, the restricted form this script writes ----------

function splitTopLevel(body) {
  const parts = [];
  let current = "";
  let quoted = false;
  for (const ch of body) {
    if (ch === '"') {
      quoted = !quoted;
    }
    if (ch === "," && !quoted) {
      parts.push(current);
      current = "";
    } else {
      current += ch;
    }
  }
  if (current.trim()) {
    parts.push(current);
  }
  return parts;
}

function parsePlan(text) {
  const rows = [];
  const errors = [];
  text.split("\n").forEach((line, index) => {
    if (!/^\s*-\s*\{/u.test(line)) {
      return;
    }
    const match = /^\s*-\s*\{(.*)\}\s*(#.*)?$/u.exec(line);
    if (!match) {
      errors.push(
        `line ${index + 1}: expected "- {name: ..., class: ...}" on one line`
      );
      return;
    }
    const row = {};
    for (const part of splitTopLevel(match[1])) {
      const kv = /^\s*([a-z-]+)\s*:\s*(.*?)\s*$/u.exec(part);
      if (!kv) {
        errors.push(`line ${index + 1}: cannot read "${part.trim()}"`);
        continue;
      }
      row[kv[1]] = kv[2].replace(/^"(.*)"$/u, "$1");
    }
    for (const key of ["class", ...ENVS]) {
      if (
        row[key] !== undefined &&
        row[key] !== "" &&
        !CLASSES.includes(row[key])
      ) {
        errors.push(
          `line ${index + 1}: ${row.name}: unknown class "${row[key]}" (one of ${CLASSES.join(", ")})`
        );
      }
    }
    if (row.pick && !["preview", "staging"].includes(row.pick)) {
      errors.push(
        `line ${index + 1}: ${row.name}: pick must be preview or staging`
      );
    }
    if (!row.name || !row.class) {
      errors.push(`line ${index + 1}: every row needs name and class`);
    }
    rows.push(row);
  });
  return { rows, errors };
}

const quote = (value) =>
  value === "" || /[\s,:{}#"]/u.test(value)
    ? `"${value.replaceAll('"', "'")}"`
    : value;

function renderPlan(rows, header) {
  const order = [
    "name",
    "class",
    ...ENVS,
    "integration",
    "pick",
    "required",
    "vercel",
    "github",
    "op",
    "code",
    "schema",
    "note",
  ];
  const out = [...header, "rows:"];
  for (const row of rows) {
    const parts = order
      .filter((k) => row[k] !== undefined && row[k] !== "")
      .map((k) => `${k}: ${quote(String(row[k]))}`);
    out.push(`  - {${parts.join(", ")}}`);
  }
  return `${out.join("\n")}\n`;
}

// ---------- classification ----------

// name -> { files, only } for what each drizzle.config.* reads (scan.mjs migrate)
function drizzleReads(rows) {
  const reads = new Map();
  for (const [file, name, use] of rows) {
    if (name && name !== "-") {
      const prev = reads.get(name) ?? { files: [], only: true };
      prev.files.push(file);
      prev.only &&= use === "only";
      reads.set(name, prev);
    }
  }
  return reads;
}

function gather(dir) {
  const vercel = new Map(); // name -> Map(vercelEnv -> state)
  const vdir = path.join(dir, "vercel");
  if (existsSync(vdir)) {
    for (const file of readdirSync(vdir).filter((f) => f.endsWith(".names"))) {
      const env = file.replace(/\.names$/u, "");
      if (env === "integration") {
        continue;
      }
      for (const [name, state] of tsv(path.join(vdir, file))) {
        if (!vercel.has(name)) {
          vercel.set(name, new Map());
        }
        vercel.get(name).set(env, state || "set");
      }
    }
  }
  const schema = new Map();
  for (const [name, required, isPublic, auditIgnore, hasValue] of tsv(
    path.join(dir, "schema.tsv")
  )) {
    schema.set(name, {
      required,
      isPublic: isPublic === "yes",
      auditIgnore: auditIgnore === "yes",
      hasValue: hasValue === "yes",
    });
  }
  const code = new Map();
  for (const [name, paths] of tsv(path.join(dir, "code.tsv"))) {
    code.set(name, paths);
  }
  const op = new Map();
  for (const [name, env, ref, status] of tsv(path.join(dir, "op.tsv"))) {
    const prev = op.get(name) ?? [];
    prev.push({ env, status, ref: ref ?? "" });
    op.set(name, prev);
  }
  return {
    vercel,
    schema,
    code,
    op,
    integration: new Set(lines(path.join(dir, "vercel", "integration.names"))),
    integrationConfig: new Map(
      tsv(path.join(dir, "vercel", "integration.tsv")).filter(([, c]) => c)
    ),
    apiMarkers: existsSync(path.join(dir, "vercel", "integration.names")),
    customDomains: new Set(lines(path.join(dir, "vercel", "custom-domains"))),
    customEnvs: lines(path.join(dir, "vercel", "custom-envs")),
    ghSecrets: new Set(lines(path.join(dir, "github", "secrets.names"))),
    ghVars: new Set(lines(path.join(dir, "github", "variables.names"))),
    workflowRefs: new Set(lines(path.join(dir, "github", "workflow-refs"))),
    betterAuth: existsSync(path.join(dir, "better-auth")),
    migrate: drizzleReads(tsv(path.join(dir, "migrate.tsv"))),
    drizzleConfigs: [
      ...new Set(tsv(path.join(dir, "migrate.tsv")).map(([file]) => file)),
    ],
  };
}

// Which database integration writes NAME, when it is a per-branch name:
// "Supabase" or "Neon", or null when it is not one. The Vercel API ties each
// integration name to a configuration, and the other names that configuration
// writes say which provider it is. Without the API, or for a configuration
// that writes only POSTGRES_*, a Supabase name on Vercel with no Neon name
// beside it says Supabase.
function dbProvider(name, facts) {
  if (!PER_BRANCH.test(name)) {
    return null;
  }
  const config = facts.integrationConfig.get(name);
  if (config) {
    const siblings = [...facts.integrationConfig]
      .filter(([, c]) => c === config)
      .map(([n]) => n);
    if (siblings.some((n) => SUPABASE_NAME.test(n))) {
      return "Supabase";
    }
    if (siblings.some((n) => NEON_NAME.test(n))) {
      return "Neon";
    }
  }
  const onVercel = [...facts.vercel.keys()];
  if (
    SUPABASE_OWNS.test(name) &&
    onVercel.some((n) => SUPABASE_NAME.test(n)) &&
    !onVercel.some((n) => NEON_NAME.test(n))
  ) {
    return "Supabase";
  }
  return "Neon";
}

function propose(name, facts) {
  const v = facts.vercel.get(name) ?? new Map();
  const s = facts.schema.get(name);
  const reads = facts.code.has(name) || s?.auditIgnore;
  const inGithub = facts.ghSecrets.has(name) || facts.ghVars.has(name);
  const states = new Set(v.values());
  const row = { name };
  const notes = [];

  const marked = facts.integration.has(name);
  const hostOwned = HOST_OWNED.find(([re]) => re.test(name));
  const provider = dbProvider(name, facts);
  const perBranch = provider !== null;
  const onVercel = v.size > 0;
  // A known integration's name that no code reads is the integration's even
  // when the API leaves it unmarked (PostHog's marketplace variables).
  if (
    marked ||
    (onVercel && hostOwned && !reads) ||
    (!facts.apiMarkers && onVercel && (hostOwned || perBranch))
  ) {
    row.integration = "yes";
  }

  const mig = facts.migrate.get(name);
  if (name === MIGRATE_URL || mig?.only) {
    row.class = "migrate-owner";
    if (name === MIGRATE_URL) {
      notes.push(
        `the migration job's URL: log in as the role that owns the schema; Karel sets it in staging and prod by hand (migrate.sh set ${MIGRATE_URL}), never in the app schema; test it with db-check`
      );
      if (s && !s.required.startsWith("ignored")) {
        notes.push(
          "the app schema declares it: remove it, so no build or runtime loads it"
        );
      }
    } else {
      notes.push(
        `only ${mig.files.join(", ")} reads it, so it is the migration URL: replace it with ${MIGRATE_URL} (the schema owner), leave it out of the app schema, and point drizzle's config at ${MIGRATE_URL}`
      );
    }
  } else if (HOST_READ.test(name)) {
    row.class = "host-kept";
    notes.push(
      name === "_VARLOCK_ENV_KEY"
        ? "decrypts the frozen build; lives only on the host"
        : "the host reads it itself (Vercel Cron's bearer token)"
    );
  } else if (row.integration && provider === "Supabase") {
    row.class = "host-kept";
    notes.push(
      "Supabase integration: it writes this in every environment, production included, and marks it Sensitive, so it stays on Vercel; import skips it and op-map.txt needs no line"
    );
  } else if (row.integration && perBranch && reads) {
    row.class = "app-secret";
    row.staging = "host-kept";
    notes.push(
      `${provider} writes a URL per preview branch, which stays on Vercel; dev and prod go to Infisical for laptops and CI`
    );
  } else if (row.integration && (hostOwned || !reads)) {
    row.class = "host-kept";
    notes.push(
      `written by ${hostOwned ? hostOwned[1] : "a Vercel integration"}`
    );
  } else if (!s && !reads && inGithub && !onVercel) {
    row.class = "ci-only";
    notes.push(
      facts.workflowRefs.has(name)
        ? "only workflows use it"
        : "in GitHub, no workflow or code reads it: check before keeping"
    );
  } else if (!s && !reads && !facts.workflowRefs.has(name)) {
    row.class = "unused";
    notes.push("no schema entry, and no code or workflow reads it: delete it");
  } else if (!s && !reads && facts.workflowRefs.has(name)) {
    row.class = "ci-only";
    notes.push("only workflows use it");
  } else {
    const creds = states.has("creds");
    const publicByName =
      PUBLIC_NAME.test(name) && !CREDENTIAL_URL.test(name) && !creds;
    row.class = s?.isPublic || publicByName ? "app-public" : "app-secret";
    if (publicByName && s && !s.isPublic) {
      notes.push(
        "matches a public pattern but the schema marks it sensitive: mark it @public, since values in responses or redirects must be @public"
      );
    } else if (publicByName && !s?.isPublic) {
      notes.push("public by name");
    }
    if (!s) {
      notes.push("code reads it but the schema has no entry: add one");
    }
    if (row.integration) {
      notes.push(
        "a Vercel integration also writes it: cleanup leaves Vercel's copy"
      );
    }
    if (SITE_URL.test(name)) {
      for (const env of facts.customEnvs) {
        if (v.has(env) && facts.customDomains.has(env)) {
          row.staging = "per-env-override";
          notes.push(
            `set on the ${env} custom environment, which has a custom domain Vercel exposes no variable for`
          );
        }
      }
    }
  }

  if (s && row.class !== "migrate-owner") {
    row.required = s.required;
  }
  row.vercel = [...v.keys()].sort().join(" ");
  row.github = [
    facts.ghSecrets.has(name) ? "secret" : "",
    facts.ghVars.has(name) ? "variable" : "",
  ]
    .filter(Boolean)
    .join(" ");
  row.op = (facts.op.get(name) ?? [])
    .map((o) => `${o.env}:${o.status}`)
    .join(" ");
  row.code = facts.code.get(name) ?? (s?.auditIgnore ? "library" : "");
  row.schema = s ? (s.isPublic ? "public" : "sensitive") : "";
  if (states.has("sensitive") && row.class.startsWith("app-")) {
    notes.push(
      "Vercel hides it (Sensitive): import reads it from op-map.txt or keeps a value set by hand"
    );
  }
  for (const o of facts.op.get(name) ?? []) {
    // op://vault/item/field: the item or field names another env var.
    const tokens = o.ref
      .replace(/^op:\/\/[^/]*\//u, "")
      .split("/")
      .map((t) => t.toUpperCase().replaceAll(/[^A-Z0-9]+/gu, "_"));
    const other = tokens.find((t) => t !== name && facts.allNames.has(t));
    if (other && !tokens.includes(name)) {
      notes.push(
        `op-map.txt reference for ${o.env} names ${other}: rename the 1Password item or field to ${name}`
      );
    }
    if (o.status !== "ok") {
      notes.push(`op-map.txt reference for ${o.env} does not resolve`);
    }
  }
  if (
    row.class.startsWith("app-") &&
    !onVercel &&
    !inGithub &&
    !facts.op.has(name)
  ) {
    notes.push(
      s?.required === "all"
        ? "no host, GitHub or op-map value: set it with `migrate.sh set` before import"
        : "no host value (local or e2e only): import skips it; set it with `migrate.sh set` if an environment needs it"
    );
  }
  if (facts.ghSecrets.has(name) && row.class.startsWith("app-")) {
    notes.push(
      "also a GitHub secret: once CI reads it from Infisical (PR 3), cleanup lists the GitHub copy for deletion"
    );
  }
  const rename = row.integration ? null : dbRename(name);
  if (rename) {
    notes.push(
      `rename to ${rename.want}: ${rename.why} (references/db-roles.md)`
    );
  }
  row.note = notes.join("; ");
  return row;
}

function build(dir, planPath, dryRun) {
  const facts = gather(dir);
  const names = new Set([
    ...facts.vercel.keys(),
    ...facts.schema.keys(),
    ...facts.code.keys(),
    ...facts.ghSecrets,
    ...facts.ghVars,
  ]);
  if (facts.betterAuth && facts.schema.has("BETTER_AUTH_SECRET")) {
    names.add("BETTER_AUTH_SECRETS");
  }
  if (facts.drizzleConfigs.length > 0) {
    names.add(MIGRATE_URL);
  }
  facts.allNames = new Set([...names, ...facts.op.keys()]);
  const kept = new Map();
  if (existsSync(planPath)) {
    const { rows, errors } = parsePlan(readFileSync(planPath, "utf-8"));
    if (errors.length) {
      process.stderr.write(
        `${planPath} is malformed, fix it or delete it:\n${errors.join("\n")}\n`
      );
      return 1;
    }
    for (const row of rows) {
      kept.set(row.name, row);
    }
  }
  const rows = [];
  const report = [];
  for (const name of [...names].sort()) {
    if (PLATFORM.test(name)) {
      continue;
    }
    const s = facts.schema.get(name);
    const migrateName = name === MIGRATE_URL || facts.migrate.get(name)?.only;
    if (!migrateName && (s?.hasValue || s?.required === "ignored")) {
      continue;
    }
    const row = propose(name, facts);
    if (name === "BETTER_AUTH_SECRETS" && !s) {
      row.class = "app-secret";
      row.required = "all";
      row.note =
        "Better Auth: declare it @required now and set it to 1:<that environment's BETTER_AUTH_SECRET>, so a later rotation signs nobody out";
    }
    let status = "new";
    const prev = kept.get(name);
    if (prev) {
      const proposed = [row.class, ...ENVS.map((e) => row[e] ?? "")].join("|");
      const decided = [prev.class, ...ENVS.map((e) => prev[e] ?? "")].join("|");
      status = proposed === decided ? "same" : "kept";
      if (status === "kept") {
        // A class set by an earlier inventory looks the same as Karel's own
        // edit, so say what inventory would choose now.
        const now = [
          `class: ${row.class}`,
          ...ENVS.filter((e) => row[e]).map((e) => `${e}: ${row[e]}`),
        ].join(", ");
        row.note = [`inventory now proposes ${now}`, row.note]
          .filter(Boolean)
          .join("; ");
      }
      for (const key of ["class", ...ENVS, "pick"]) {
        if (prev[key] !== undefined) {
          row[key] = prev[key];
        } else if (key !== "class") {
          row[key] = undefined;
        }
      }
    }
    rows.push(row);
    const envs = ENVS.filter((e) => row[e])
      .map((e) => `${e}=${row[e]}`)
      .join(" ");
    report.push([status, name, row.class, envs, row.note]);
  }
  for (const name of kept.keys()) {
    if (!names.has(name)) {
      report.push([
        "gone",
        name,
        kept.get(name).class,
        "",
        "no source has it any more; dropped from the plan",
      ]);
    }
  }
  const pad = (s, n) => (s.length >= n ? `${s} ` : s.padEnd(n));
  for (const [status, name, klass, envs, note] of report) {
    process.stdout.write(
      `${pad(status, 6)}${pad(name, 40)}${pad(klass, 18)}${pad(envs, 30)}${note}\n`
    );
  }
  const counts = CLASSES.map(
    (c) =>
      `${c} ${rows.filter((r) => [r.class, ...ENVS.map((e) => r[e])].includes(c)).length}`
  ).join(", ");
  process.stdout.write(`plan: ${rows.length} names (${counts})\n`);
  if (!dryRun) {
    writeFileSync(
      planPath,
      renderPlan(rows, [
        "# secrets-plan.yaml, written by scripts/secrets/migrate.sh inventory. Names only, never values.",
        "# Review each row's class with Claude once, edit it here, then run compare, import and verify.",
        `# Classes: ${CLASSES.join(", ")}.`,
        "# dev / staging / prod override the class for one Infisical environment. pick: preview|staging",
        "# chooses which Vercel environment staging imports from when compare says they differ.",
        "# Re-running inventory keeps every class set here and refreshes the other columns.",
      ])
    );
    process.stdout.write(`wrote ${planPath}\n`);
  }
  return 0;
}

function rowsOut(planPath) {
  const { rows, errors } = parsePlan(read(planPath));
  if (errors.length) {
    process.stderr.write(`${errors.join("\n")}\n`);
    return 1;
  }
  for (const row of rows) {
    const per = ENVS.map((e) => row[e] || row.class);
    process.stdout.write(
      `${[row.name, ...per, row.integration || "no", row.pick || "-", row.required || "optional"].join("\t")}\n`
    );
  }
  return 0;
}

const [mode, ...args] = process.argv.slice(2);
if (mode === "build") {
  process.exit(build(args[0], args[1], args.includes("--dry-run")));
} else if (mode === "rows") {
  process.exit(rowsOut(args[0]));
} else if (mode === "check") {
  const { errors } = parsePlan(read(args[0]));
  if (errors.length) {
    process.stderr.write(`${errors.join("\n")}\n`);
  }
  process.exit(errors.length ? 1 : 0);
} else {
  process.stderr.write(
    "usage: plan.mjs build INV_DIR PLAN [--dry-run] | rows PLAN | check PLAN\n"
  );
  process.exit(2);
}
