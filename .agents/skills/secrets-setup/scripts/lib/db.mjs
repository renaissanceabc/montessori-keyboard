// Drizzle migrations for migrate.sh and for the repo's migration job. Prints
// names, tags, counts, roles and Postgres error codes, never a connection
// string or a row.
//
//   db.mjs check DB_DIR             who the URL logs in as, who owns the tables,
//                                   whether it may CREATE, and the last applied
//                                   migration against the journal
//   db.mjs check DB_DIR --as app    the app's URL: owns no table, may not
//                                   CREATE, can read and write every table
//   db.mjs check DB_DIR --as readonly   the agents' URL: owns nothing, may
//                                   not CREATE or write, can read every table
//   db.mjs migrate DB_DIR           apply the pending migrations in one
//                                   transaction: `ok <tag>` per migration, or
//                                   `FAIL <tag> statement n/m: <code> <message>`
//   db.mjs migrate DB_DIR --rollback   the same, then always roll back (the
//                                   dry run before a promotion)
//
// DB_DIR holds the drizzle folder (`drizzle/meta/_journal.json` and
// `drizzle/<tag>.sql`) and resolves `pg`. The URL comes from the file named
// by --url-file (migrate.sh writes it in its private temp folder), or from
// the env var named by --url-env (default DATABASE_URL_MIGRATE), which is how
// the CI job gets it from `varlock run`. --schemas (default public,drizzle)
// names the schemas the app's migrations own; a host's own schemas (Supabase's
// auth, storage, ...) are left out of every check.
//
// Tracking matches drizzle-kit: drizzle.__drizzle_migrations(hash, created_at)
// with hash the SHA-256 of the .sql file and created_at the journal's `when`.
// A migration counts as applied when its `when` is at or before the newest
// created_at (drizzle-kit's own rule), or its hash or tag is recorded.
import { createHash } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";

const BREAK = "--> statement-breakpoint";
// The tables in the given schemas, read from the catalog so a role without
// USAGE on a schema can still be checked. An extension's own tables
// (PostGIS's spatial_ref_sys) belong to whoever installed it, so they are out.
const TABLES = `SELECT c.oid, n.nspname AS schemaname, pg_get_userbyid(c.relowner) AS tableowner
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
 WHERE c.relkind IN ('r', 'p') AND n.nspname = ANY($1)
   AND NOT EXISTS (SELECT 1 FROM pg_depend d
                    WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid AND d.deptype = 'e')`;

function options(argv) {
  const o = {
    dir: "",
    rollback: false,
    urlEnv: "DATABASE_URL_MIGRATE",
    urlFile: "",
    migrations: "drizzle",
    as: "migrate",
    schemas: ["public", "drizzle"],
  };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--rollback") {
      o.rollback = true;
    } else if (a === "--url-env") {
      i += 1;
      o.urlEnv = argv[i];
    } else if (a === "--url-file") {
      i += 1;
      o.urlFile = argv[i];
    } else if (a === "--migrations") {
      i += 1;
      o.migrations = argv[i];
    } else if (a === "--as") {
      i += 1;
      o.as = argv[i];
    } else if (a === "--schemas") {
      i += 1;
      o.schemas = argv[i].split(/[\s,]+/u).filter(Boolean);
    } else {
      o.dir = a;
    }
  }
  return o;
}

const say = (status, label, detail) =>
  process.stdout.write(`${status}\t${label}\t${detail}\n`);

function readUrl(o) {
  if (o.urlFile) {
    return readFileSync(o.urlFile, "utf-8").trim();
  }
  return (process.env[o.urlEnv] ?? "").trim();
}

// Anything in an error message that came from the URL is cut out.
function scrubber(url) {
  const parts = [url];
  try {
    const u = new URL(url);
    parts.push(u.password, decodeURIComponent(u.password), u.host, u.hostname);
  } catch {
    // not a URL: the whole string is still cut
  }
  const cut = parts.filter((p) => p && p.length >= 4);
  return (text) => {
    let t = String(text ?? "");
    for (const p of cut) {
      t = t.split(p).join("<redacted>");
    }
    return t;
  };
}

function journal(o) {
  const dir = path.join(o.dir, o.migrations);
  const file = path.join(dir, "meta", "_journal.json");
  if (!existsSync(file)) {
    return { dir, entries: null };
  }
  const entries = JSON.parse(readFileSync(file, "utf-8")).entries ?? [];
  return {
    dir,
    entries: entries.map((e) => {
      const sql = readFileSync(path.join(dir, `${e.tag}.sql`), "utf-8");
      return {
        tag: e.tag,
        when: Number(e.when),
        sql,
        hash: createHash("sha256").update(sql).digest("hex"),
      };
    }),
  };
}

async function applied(client) {
  const exists = await client.query(
    "SELECT to_regclass('drizzle.__drizzle_migrations') IS NOT NULL AS ok"
  );
  if (!exists.rows[0].ok) {
    return { rows: [], last: null };
  }
  const { rows } = await client.query(
    "SELECT hash, created_at FROM drizzle.__drizzle_migrations ORDER BY created_at"
  );
  const last = rows.length ? Number(rows.at(-1).created_at) : null;
  return { rows, last };
}

function pendingOf(entries, done) {
  const hashes = new Set(done.rows.map((r) => r.hash));
  return entries.filter(
    (e) =>
      !(done.last !== null && e.when <= done.last) &&
      !hashes.has(e.hash) &&
      !hashes.has(e.tag)
  );
}

async function connect(o, scrub) {
  const url = readUrl(o);
  if (!url) {
    say(
      "fail",
      "url",
      o.urlFile ? "the URL file is empty" : `${o.urlEnv} is not set`
    );
    return null;
  }
  let pg;
  try {
    pg = createRequire(path.join(path.resolve(o.dir), "package.json"))("pg");
  } catch {
    say(
      "fail",
      "pg",
      `cannot load pg from ${o.dir}: install it there (it is drizzle's Postgres driver)`
    );
    return null;
  }
  const client = new (pg.default ?? pg).Client({
    connectionString: url,
    connectionTimeoutMillis: 15_000,
  });
  try {
    await client.connect();
  } catch (error) {
    say(
      "fail",
      "connect",
      `${error.code ?? "error"} ${scrub(error.message)}`.trim()
    );
    return null;
  }
  return client;
}

async function check(o) {
  const scrub = scrubber(readUrl(o));
  const client = await connect(o, scrub);
  if (!client) {
    return 1;
  }
  let bad = 0;
  try {
    const whoResult = await client.query(
      "SELECT current_user AS role, current_database() AS db, has_database_privilege(current_database(), 'CREATE') AS dbcreate, has_schema_privilege('public', 'CREATE') AS create"
    );
    const [who] = whoResult.rows;
    say("ok", "role", `connected as ${who.role} to ${who.db}`);
    const ownerResult = await client.query(
      `SELECT tableowner AS owner, count(*)::int AS n, bool_and(pg_has_role(current_user, tableowner, 'USAGE')) AS mine
         FROM (${TABLES}) t
        GROUP BY tableowner ORDER BY tableowner`,
      [o.schemas]
    );
    const owners = ownerResult.rows;
    const foreign = owners.filter((r) => !r.mine);
    if (owners.length === 0) {
      say("warn", "owner", "no tables yet");
    } else if (foreign.length === 0) {
      say(
        "ok",
        "owner",
        `${who.role} owns all ${owners.reduce((n, r) => n + r.n, 0)} tables (${owners.map((r) => r.owner).join(", ")})`
      );
    } else {
      bad += 1;
      say(
        "fail",
        "owner",
        `${who.role} does not own ${foreign.reduce((n, r) => n + r.n, 0)} tables (owned by ${foreign.map((r) => r.owner).join(", ")}): ALTER TABLE on them fails with 42501`
      );
      say(
        "fix",
        "-",
        `point the migration URL at ${foreign.map((r) => r.owner).join(" or ")}, the role that owns the schema, not the app's role`
      );
    }
    if (who.create && who.dbcreate) {
      say(
        "ok",
        "create",
        `${who.role} may CREATE in the database and in public`
      );
    } else {
      bad += 1;
      say(
        "fail",
        "create",
        `${who.role} may not CREATE ${who.create ? "in the database (CREATE SCHEMA drizzle)" : "in schema public"}`
      );
    }
    const j = journal(o);
    if (!j.entries) {
      say("warn", "journal", `no ${path.join(j.dir, "meta", "_journal.json")}`);
      return bad ? 1 : 0;
    }
    let done;
    try {
      done = await applied(client);
    } catch (error) {
      say(
        "fail",
        "applied",
        `cannot read drizzle.__drizzle_migrations: ${error.code ?? "error"} ${scrub(error.message)}`
      );
      return 1;
    }
    const lastTag =
      done.last === null
        ? null
        : (j.entries.findLast((e) => e.when <= done.last)?.tag ?? null);
    const newest = j.entries.at(-1);
    if (done.last === null) {
      say(
        "warn",
        "applied",
        "no drizzle.__drizzle_migrations table: nothing applied yet"
      );
    } else if (newest && done.last > newest.when) {
      bad += 1;
      say(
        "fail",
        "applied",
        "the database has a migration newer than this branch's journal: was it applied from another branch?"
      );
    } else {
      say(
        "ok",
        "applied",
        `last applied ${lastTag ?? "(before the journal)"}, ${done.rows.length} recorded`
      );
    }
    const pending = pendingOf(j.entries, done);
    say(
      "ok",
      "pending",
      pending.length
        ? `${pending.length}: ${pending.map((e) => e.tag).join(", ")}`
        : "none"
    );
  } catch (error) {
    bad += 1;
    say("fail", "check", `${error.code ?? "error"} ${scrub(error.message)}`);
  } finally {
    await client.end();
  }
  return bad ? 1 : 0;
}

const sum = (rows) => rows.reduce((n, r) => n + r.n, 0);

// The app's and the agents' URLs: what the role may do, never what it did.
async function access(o) {
  const scrub = scrubber(readUrl(o));
  const client = await connect(o, scrub);
  if (!client) {
    return 1;
  }
  const writer = o.as === "app";
  const fail = (label, detail, fix) => {
    say("fail", label, detail);
    if (fix) {
      say("fix", "-", fix);
    }
  };
  let bad = 0;
  try {
    const whoResult = await client.query(
      `SELECT current_user AS role, current_database() AS db, r.rolsuper AS super, r.rolbypassrls AS bypass,
              has_database_privilege(current_database(), 'CREATE') AS dbcreate,
              current_setting('default_transaction_read_only') AS ro
         FROM pg_roles r WHERE r.rolname = current_user`
    );
    const [who] = whoResult.rows;
    say("ok", "role", `connected as ${who.role} to ${who.db}`);
    if (who.super) {
      bad += 1;
      fail(
        "super",
        `${who.role} is a superuser`,
        `point this URL at the ${o.as} role (references/db-roles.md)`
      );
    } else if (who.bypass) {
      say(
        "warn",
        "rls",
        `${who.role} has BYPASSRLS: row-level security does not apply to it (the Supabase variant grants it on purpose, so ${who.role} keeps seeing every row)`
      );
    }
    const ownResult = await client.query(
      `SELECT tableowner AS owner, count(*)::int AS n FROM (${TABLES}) t
        WHERE pg_has_role(current_user, tableowner, 'USAGE')
        GROUP BY tableowner`,
      [o.schemas]
    );
    if (ownResult.rows.length) {
      bad += 1;
      fail(
        "owner",
        `${who.role} owns ${sum(ownResult.rows)} tables (as ${ownResult.rows.map((r) => r.owner).join(", ")}): a bug or an injection here can ALTER or DROP them`,
        `point this URL at the ${o.as} role, which owns nothing; the tables belong to migrate (references/db-roles.md)`
      );
    } else {
      say("ok", "owner", `${who.role} owns no table`);
    }
    const createResult = await client.query(
      "SELECT nspname AS schema FROM pg_namespace WHERE nspname = ANY($1) AND has_schema_privilege(nspname, 'CREATE')",
      [o.schemas]
    );
    if (createResult.rows.length || who.dbcreate) {
      bad += 1;
      fail(
        "create",
        `${who.role} may CREATE in ${[...(who.dbcreate ? ["the database"] : []), ...createResult.rows.map((r) => r.schema)].join(", ")}`,
        `REVOKE CREATE ON SCHEMA ${createResult.rows.map((r) => r.schema).join(", ") || "public"} FROM ${who.role}${who.dbcreate ? `; REVOKE CREATE ON DATABASE ${who.db} FROM ${who.role}` : ""} (as migrate)`
      );
    } else {
      say("ok", "create", `${who.role} may not CREATE`);
    }
    const data = o.schemas.filter((x) => x !== "drizzle");
    const tableResult = await client.query(
      `SELECT count(*)::int AS n,
              count(*) FILTER (WHERE NOT has_table_privilege(t.oid, 'SELECT'))::int AS noread,
              count(*) FILTER (WHERE NOT has_table_privilege(t.oid, 'INSERT')
                                  OR NOT has_table_privilege(t.oid, 'UPDATE')
                                  OR NOT has_table_privilege(t.oid, 'DELETE'))::int AS nowrite,
              count(*) FILTER (WHERE has_table_privilege(t.oid, 'INSERT,UPDATE,DELETE,TRUNCATE'))::int AS anywrite
         FROM (${TABLES}) t`,
      [data]
    );
    const [t] = tableResult.rows;
    if (t.n === 0) {
      say("warn", "tables", `no tables in ${data.join(", ")} yet`);
    } else if (t.noread) {
      say(
        "warn",
        "read",
        `${who.role} cannot read ${t.noread} of ${t.n} tables: the default privileges miss them (references/db-roles.md)`
      );
    } else {
      say("ok", "read", `${who.role} can read all ${t.n} tables`);
    }
    if (writer && t.n && t.nowrite) {
      say(
        "warn",
        "write",
        `${who.role} cannot write ${t.nowrite} of ${t.n} tables: grant INSERT, UPDATE, DELETE if the app writes them`
      );
    } else if (writer && t.n) {
      say("ok", "write", `${who.role} can write all ${t.n} tables`);
    }
    if (!writer) {
      if (t.anywrite) {
        bad += 1;
        fail(
          "write",
          `${who.role} can write ${t.anywrite} of ${t.n} tables`,
          `REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON ALL TABLES IN SCHEMA ${data.join(", ")} FROM ${who.role} (as migrate)`
        );
      } else {
        say("ok", "write", `${who.role} cannot write any table`);
      }
      if (who.ro === "on") {
        say("ok", "readonly", "every transaction starts read-only");
      } else {
        say(
          "warn",
          "readonly",
          `ALTER ROLE ${who.role} SET default_transaction_read_only = on, so a function with side effects fails too`
        );
      }
    }
  } catch (error) {
    bad += 1;
    say("fail", "check", `${error.code ?? "error"} ${scrub(error.message)}`);
  } finally {
    await client.end();
  }
  return bad ? 1 : 0;
}

async function migrate(o) {
  const scrub = scrubber(readUrl(o));
  const j = journal(o);
  if (!j.entries) {
    say("fail", "journal", `no ${path.join(j.dir, "meta", "_journal.json")}`);
    return 1;
  }
  const client = await connect(o, scrub);
  if (!client) {
    return 1;
  }
  let failed = false;
  try {
    await client.query("BEGIN");
    if (o.rollback) {
      // DDL holds locks until the rollback: keep a dry run on prod short.
      await client.query(
        `SET LOCAL lock_timeout = '${Number(process.env.DB_DRYRUN_LOCK_TIMEOUT_MS ?? 5000)}ms'`
      );
      await client.query(
        `SET LOCAL statement_timeout = '${Number(process.env.DB_DRYRUN_STATEMENT_TIMEOUT_MS ?? 60_000)}ms'`
      );
    }
    await client.query("CREATE SCHEMA IF NOT EXISTS drizzle");
    await client.query(
      "CREATE TABLE IF NOT EXISTS drizzle.__drizzle_migrations (id SERIAL PRIMARY KEY, hash text NOT NULL, created_at bigint)"
    );
    const pending = pendingOf(j.entries, await applied(client));
    if (pending.length === 0) {
      say("ok", "pending", "nothing to apply");
    }
    for (const e of pending) {
      const statements = e.sql
        .split(BREAK)
        .map((s) => s.trim())
        .filter(Boolean);
      for (const [i, stmt] of statements.entries()) {
        try {
          await client.query(stmt);
        } catch (error) {
          process.stdout.write(
            `FAIL ${e.tag} statement ${i + 1}/${statements.length}: ${error.code ?? "?"} ${scrub(error.message)}\n`
          );
          failed = true;
          break;
        }
      }
      if (failed) {
        break;
      }
      await client.query(
        "INSERT INTO drizzle.__drizzle_migrations (hash, created_at) VALUES ($1, $2)",
        [e.hash, e.when]
      );
      process.stdout.write(`ok ${e.tag} (${statements.length} statements)\n`);
    }
    if (failed || o.rollback) {
      await client.query("ROLLBACK");
      if (o.rollback) {
        say(
          failed ? "fail" : "ok",
          "rollback",
          `rolled back: nothing was changed${failed ? "" : `, ${pending.length} migration(s) would apply`}`
        );
      }
    } else {
      await client.query("COMMIT");
    }
  } catch (error) {
    failed = true;
    await client.query("ROLLBACK").catch(() => null);
    say("fail", "migrate", `${error.code ?? "error"} ${scrub(error.message)}`);
  } finally {
    await client.end();
  }
  return failed ? 1 : 0;
}

const [mode, ...rest] = process.argv.slice(2);
const o = options(rest);
const ROLES = new Set(["migrate", "app", "readonly"]);
if (
  (mode !== "check" && mode !== "migrate") ||
  !o.dir ||
  !ROLES.has(o.as) ||
  (mode === "migrate" && o.as !== "migrate")
) {
  process.stderr.write(
    "usage: db.mjs check|migrate DB_DIR [--as migrate|app|readonly] [--rollback] [--url-file F | --url-env NAME] [--migrations drizzle] [--schemas public,drizzle]\n"
  );
  process.exit(2);
}
if (mode === "migrate") {
  process.exitCode = await migrate(o);
} else {
  process.exitCode = await (o.as === "migrate" ? check(o) : access(o));
}
