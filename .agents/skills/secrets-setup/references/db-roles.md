# Database roles

Every Postgres database gets the same three roles. Each project has its own database, so the names carry no project prefix.

| Role | Owns | May | Who logs in as it | URL |
|---|---|---|---|---|
| `migrate` | the schema: every table, sequence, view, type and function the migrations create | DDL and DML | the migration job only | `DATABASE_URL_MIGRATE` |
| `app` | nothing | read and write rows | the app at runtime | `DATABASE_URL`, `DATABASE_URL_UNPOOLED` |
| `readonly` | nothing | read rows | agents, MCP, Studio, backups | `DATABASE_URL_READONLY` |

On Supabase the migration role is `postgres` itself, not `migrate`, because the Supabase CLI, its GitHub integration and the dashboard all migrate as `postgres`. See [Supabase](#supabase).

Admin is not a database role. An admin page is the app checking who the user is (an allowlist, `user_metadata.role`, Cloudflare Access), and it reads and writes rows as `app`.

## Env var names

`DATABASE_URL[_ROLE][_UNPOOLED]`:

- No role means `app`. No `_UNPOOLED` means the pooled connection.
- `DATABASE_URL_MIGRATE` is always the direct connection, so it has no `_UNPOOLED` form.
- The environment is never in the name. Prod or staging is the Infisical project and environment that holds the value, so `DATABASE_URL_PROD`, `STAGING_DATABASE_URL` and `PRODUCTION_DATABASE_URL` all become `DATABASE_URL` in the right place.
- A direct URL is `_UNPOOLED`, as the Neon and Supabase integrations write it, so `DATABASE_DIRECT_URL` becomes `DATABASE_URL_UNPOOLED`.

`inventory` notes each name that breaks these rules, with the name to use. An integration-owned name (`POSTGRES_URL_NON_POOLING`) is left alone.

Only the migration job's own schema (`<app>/migrate/.env.schema`) declares `DATABASE_URL_MIGRATE`. `DATABASE_URL_READONLY` goes in no app schema either: an agent or Studio reads it through `infisical run` on a laptop. Neither is in Vercel.

## Run it

Karel runs the SQL once per database (dev, staging, prod), connected directly (not through the pooler) as the role that owns the schema today: `neondb_owner` on Neon, `postgres` on Supabase. Values never pass through Claude, so a password is set with psql's `\password <role>`, which prompts and keeps it out of files and shell history. Take each password from a generated 1Password item, and put the resulting URLs in Infisical with `migrate.sh set`.

Then `migrate.sh db-check --env staging` and `--env prod` test all three URLs:

- `DATABASE_URL_MIGRATE` owns every table and may CREATE.
- `DATABASE_URL` owns no table, may not CREATE, and can read and write every table.
- `DATABASE_URL_READONLY` owns no table, may not CREATE or write, and can read every table.

Retiring the old role (revoking its login, then `DROP ROLE`) is a delete, so Karel does it after a week of clean deploys.

## Neon

```sql
-- As neondb_owner, on the direct (unpooled) connection.
-- Roles made here, not in the Neon console: console roles join neon_superuser.
CREATE ROLE migrate LOGIN;
CREATE ROLE app LOGIN;
CREATE ROLE readonly LOGIN;
ALTER ROLE readonly SET default_transaction_read_only = on;
GRANT migrate TO CURRENT_USER;  -- lets the current owner hand its objects over

DO $$ BEGIN EXECUTE format('GRANT CREATE ON DATABASE %I TO migrate', current_database()); END $$;
GRANT USAGE, CREATE ON SCHEMA public TO migrate;
CREATE SCHEMA IF NOT EXISTS drizzle;
ALTER SCHEMA drizzle OWNER TO migrate;

-- Hand every object in public and drizzle to migrate. A sequence a column owns
-- moves with its table, and an extension's objects stay with the extension.
DO $$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT format('ALTER %s %I.%I OWNER TO migrate',
             CASE c.relkind WHEN 'v' THEN 'VIEW' WHEN 'm' THEN 'MATERIALIZED VIEW'
                            WHEN 'S' THEN 'SEQUENCE' WHEN 'f' THEN 'FOREIGN TABLE' ELSE 'TABLE' END,
             n.nspname, c.relname) AS q
      FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname IN ('public', 'drizzle') AND c.relkind IN ('r', 'p', 'v', 'm', 'S', 'f')
       AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = c.oid AND d.deptype IN ('a', 'i', 'e'))
    UNION ALL
    SELECT format('ALTER ROUTINE %s OWNER TO migrate', p.oid::regprocedure)
      FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname IN ('public', 'drizzle') AND p.prokind IN ('f', 'p')
       AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = p.oid AND d.deptype = 'e')
    UNION ALL
    SELECT format('ALTER %s %I.%I OWNER TO migrate', CASE t.typtype WHEN 'd' THEN 'DOMAIN' ELSE 'TYPE' END, n.nspname, t.typname)
      FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace
     WHERE n.nspname IN ('public', 'drizzle') AND t.typtype IN ('e', 'd')
       AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = t.oid AND d.deptype = 'e')
  LOOP
    EXECUTE r.q;
  END LOOP;
END $$;

-- Rows, never DDL.
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO app, readonly;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO app;
GRANT USAGE, SELECT, UPDATE ON ALL SEQUENCES IN SCHEMA public TO app;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO readonly;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA public TO readonly;

-- The same for every table the migrations create later.
ALTER DEFAULT PRIVILEGES FOR ROLE migrate IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app;
ALTER DEFAULT PRIVILEGES FOR ROLE migrate IN SCHEMA public GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO app;
ALTER DEFAULT PRIVILEGES FOR ROLE migrate IN SCHEMA public GRANT SELECT ON TABLES TO readonly;
ALTER DEFAULT PRIVILEGES FOR ROLE migrate IN SCHEMA public GRANT SELECT ON SEQUENCES TO readonly;

\password migrate
\password app
\password readonly
```

Neon rejects a weak password, so use a generated one. A Neon preview branch copies the roles and their passwords from its parent.

## Supabase

The migration role stays `postgres`, so this creates only `app` and `readonly`. `DATABASE_URL_MIGRATE` is the `postgres` URL on the direct connection (port 5432).

```sql
-- As postgres, on the direct connection.
CREATE ROLE app LOGIN;
CREATE ROLE readonly LOGIN;
ALTER ROLE readonly SET default_transaction_read_only = on;

-- postgres skips row-level security today, and so does every query the app
-- sends through Drizzle. These keep that, so nothing changes for the app.
-- Postgres 16 or later: on 15 this needs a superuser, so the app would need
-- RLS policies of its own instead.
ALTER ROLE app BYPASSRLS;
ALTER ROLE readonly BYPASSRLS;

-- A request that runs `SET LOCAL ROLE authenticated` (RLS for one user) keeps working.
GRANT authenticated TO app;

REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO app, readonly;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO app;
GRANT USAGE, SELECT, UPDATE ON ALL SEQUENCES IN SCHEMA public TO app;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO readonly;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA public TO readonly;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO app;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT SELECT ON TABLES TO readonly;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT SELECT ON SEQUENCES TO readonly;

\password app
\password readonly
```

Through Supavisor, the pooler's user name is `app.<project-ref>`, not `app`. The direct connection uses the plain name.

The app's own Supabase keys are a separate question. `SUPABASE_SERVICE_ROLE_KEY` (or `SUPABASE_SECRET_KEY`) skips RLS through the REST API, so it belongs on the server only, and only where the code needs it.

Set `DB_SCHEMAS` in `migrate.env` when the migrations own schemas beyond `public` and `drizzle`. Supabase's own schemas (`auth`, `storage`, `realtime` and the rest) are left out of every check.
