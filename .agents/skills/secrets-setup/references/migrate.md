# migrate.sh: the scripted move

`scripts/migrate.sh` in this skill moves one repo's values from Vercel and 1Password into Infisical. Karel runs it on his laptop. You write its config, read what he pastes back, and propose the plan. You never run it against real values.

## Setting it up in the repo (PR 1)

1. Copy `scripts/migrate.sh`, `scripts/lib/`, and `scripts/op-map.txt` from this skill to the repo's `scripts/secrets/`.
2. Copy `scripts/migrate.env.example` to `scripts/secrets/migrate.env` and fill it in from the repo. Nothing in it is a secret. The two Infisical project IDs come later from Karel: leave them empty until he sends them, and `doctor` says so.
3. Add `scripts/secrets/secrets-plan.yaml` once `inventory` has written it and Karel has reviewed it. It is names and classes only.
4. Commit all of it with `needs-human`. Change the script only where the repo needs something it does not do, and run devkit's harness (`tests/secrets-migrate/run.sh`) against the change first.

It needs bash 3.2 or later (macOS's own is fine), `node` 18+, `jq`, `curl`, and the `vercel`, `gh`, `op`, and `infisical` CLIs, each signed in. `doctor` prints one fix command for each one that is missing. The Vercel CLI is often not installed: `bun add -g vercel`, `vercel login`, then `vercel link` in `APP_DIR`.

## Subcommands

Every subcommand prints one line per check, `STATUS NAME ENV DETAIL`, and exits 1 when any line is a failure (`fail`, `missing`, `mismatch`, `conflict`, `sensitive`, `placeholder`, `refused`). Each one is idempotent and takes `--dry-run`, which changes nothing and prints `would-…` lines. `--env dev|staging|prod` (repeatable), or `IMPORT_ENVS="staging prod"`, limits a run to some Infisical environments.

| Subcommand | Does | Changes anything? |
| --- | --- | --- |
| `doctor` | Tools and logins, the Vercel link, both Infisical projects and their environments (`dev` and `staging` in `<repo>`, no `prod` there; `prod` only in `<repo>-prod`), the four identities' OIDC subject, audience, issuer and project roles against this repo's real subjects ([identities.md](identities.md)), the `.infisical.yaml` trap, the schema header's project IDs, and the GitHub `production` environment's name case and branch rule | No |
| `inventory` | Names from every Vercel environment (custom ones such as `staging` too), with a `hidden` line for every Sensitive name per environment. Also GitHub secrets and variables (repo and environment level), the op-map, the schema, `varlock audit` (a `CODE_PATHS` entry with a `package.json` is scanned whole, a plain folder gives its subfolders, never `node_modules`, `.next` or `dist`; `AUDIT_PATHS` overrides this to match the repo's own `env:audit`), and a code scan. Writes `secrets-plan.yaml`, and adds a commented `# NAME\|env\|op://<vault>/<item>/NAME` line to `op-map.txt` for every app name Vercel hides that has no line yet | Writes the plan file, and appends commented lines to `op-map.txt` |
| `compare` | Hashes values from each source and prints `same`, `different`, or `only-in-X`: Preview against each custom environment, Vercel against 1Password, Vercel against what is already in Infisical. Then flags every app name Vercel hides with no op-map line: `fail` for prod, `warn` elsewhere, with the line to add | No |
| `import` | The plan's `app-secret` and `app-public` rows into Infisical. Production → `<repo>-prod`/`prod`, Preview and `staging` → `<repo>`/`staging`, Development → `<repo>`/`dev` | Writes Infisical |
| `verify` | Checks each project's slug, then reads back through a different path and prints `ok`, `missing`, `placeholder`, or `mismatch` per name. A name Vercel hides with no op-map line cannot be compared, so it is `fail` for prod and `warn` elsewhere. Then runs `varlock load` in a throwaway build-like folder | No |
| `db-check --env prod\|staging` | Reads `DATABASE_URL_MIGRATE` from that environment, then prints the role it logs in as, who owns the tables, whether it may `CREATE`, the last applied migration against the journal, and what is pending. Also checks that the app schema does not declare it, that `drizzle.config.*` reads it, and that the migration job's schema logs in the same way ([ci-oidc.md](ci-oidc.md#migrations)). Then tests `DATABASE_URL` and `DATABASE_URL_READONLY`: each owns no table and may not `CREATE`, the app URL can read and write every table, and the readonly URL can read but not write ([db-roles.md](db-roles.md)) | No |
| `db-dryrun --env prod\|staging` | Applies the pending migrations in one transaction with the CI runner (`lib/db.mjs`), then always rolls back. Prints `ok <tag>`, or `FAIL <tag> statement n/m: <code> <message>`. It holds locks while it runs, so it sets a 5 second lock timeout and a 60 second statement timeout | No |
| `smoke URL` | POSTs `/api/auth/sign-in/social` per provider (expects 200 with a URL), GETs `/api/auth/jwks`, the home page, and an admin route. Then counts that deploy's runtime log lines (`vercel logs`, last 30 minutes) saying `JWKS decryption failed` or Varlock's `DETECTED LEAKED SENSITIVE CONFIG`, and fails on any. It prints counts, never a log line. For an app without Better Auth, set `SMOKE_PROVIDERS=` and `SMOKE_JWKS=` empty in `migrate.env`, and smoke checks only `SMOKE_PATHS` and the logs | No |
| `cleanup [--apply]` | Lists the exact `vercel env rm` commands per environment, and the GitHub copies of app secrets once prod is verified | Only with `--apply`, after Karel types each environment's name |
| `add NAME [--public] [--required]` | Schema line, `.env.test` placeholder, e2e env entry, `varlock codegen`, install-script check | Writes repo files |
| `set NAME` | Prompts for the value in each environment with echo off, straight into Infisical | Writes Infisical |

### How values are handled

- `vercel env pull`, `op read`, and Infisical's export write into a private `mktemp -d` folder (mode 700, files 600) that is deleted on exit. Nothing else touches disk.
- Values are compared there as HMAC-SHA256 hashes under a random per-run key, so a hash is useless outside that run. The terminal only ever sees `same` or `different`.
- Each value goes to Infisical as `NAME=@<file>`, one file at a time. Never on an argument list, in a shell variable, or on the terminal.
- `vercel env pull` writes `NAME="value"` with only `\n` and `\r` escaped and inner quotes left alone, which dotenv parsers misread. `lib/env-file.mjs` undoes exactly that.
- A Vercel Sensitive var comes back as the literal `[SENSITIVE]`. It is never imported. `import` takes the value from `op-map.txt`, or keeps a value Karel set by hand in Infisical (`kept`), or fails with `sensitive`. `verify` fails with `placeholder` for any Infisical value that is still `[SENSITIVE]`.
- A hand-set value for a hidden name is not proof. education-supply's prod `BETTER_AUTH_SECRET` was hidden, a different value went into Infisical, and the build and every page passed. Only sign-in broke, with `JWKS decryption failed` in the runtime logs. So `compare` and `verify` fail a hidden prod name with no op-map line, even when Infisical holds a value. The fix is the 1Password reference for the value Vercel holds, so the two are compared.

### The `.infisical.yaml` trap

With a user login, Infisical CLI 0.45 takes the project from the nearest `.infisical.yaml` and ignores `--projectId`. Run from a repo whose `.infisical.yaml` points at `<repo>`, an earlier import wrote prod values to `<repo>`/`prod`, and its check read them back from the same place and passed. So:

- `import` and `set` run every `infisical` call in a temp folder holding its own `.infisical.yaml` for the target project, and still pass `--projectId`.
- `verify` reads from a folder with no `.infisical.yaml` above it, and checks each project's slug through the API, so a write to the wrong project cannot pass.
- `import` refuses to run while `<repo>` has a `prod` environment, and `doctor` fails on it.

## More than one app

A repo that deploys several apps as separate Vercel projects (galley's `apps/api` and `apps/share`) keeps one project pair, with a folder per app in each environment (`/api`, `/share`). Give each app its own settings file, plan and op-map, for example `scripts/secrets/migrate.api.env` with `SCHEMA`, `APP_DIR`, `VERCEL_PROJECT`, `CODE_PATHS`, `PLAN`, `OP_MAP` and `INFISICAL_PATH=/api`. Then run every subcommand once per app: `MIGRATE_CONFIG=scripts/secrets/migrate.api.env scripts/secrets/migrate.sh doctor`.

- With `INFISICAL_PATH` set, every `sm secrets` read and write and `sm run` gets `--path`, so `compare`, `import`, `set`, `verify` and `varlock load` see only that folder. The environment checks in `doctor` and the `prod` guard in `import` still read the root.
- `doctor` warns while the folder is missing, and `import` and `set` create it (and its parents).
- A value both apps read lives in both folders. Each app's `compare` checks its copy against its own Vercel project.
- `migrate.sh` reads one schema file per app and `verify` copies only that file, so each app's `.env.schema` is self-contained, not `@import`ed from a shared one.
- An app with no secret (a static site reading public URLs) gets a schema but no settings file, no folder and no identity.

## The plan file

`inventory` writes `secrets-plan.yaml`, one row per name, one line per row:

```yaml
- {name: GOOGLE_CLIENT_ID, class: app-public, required: all, vercel: development preview production staging, code: apps/web, schema: public}
- {name: NEXT_PUBLIC_SITE_URL, class: app-public, staging: per-env-override, ...}
- {name: DATABASE_URL, class: app-secret, staging: host-kept, integration: yes, ...}
```

Karel edits `class`, a per-environment class (`dev`, `staging`, `prod`), or `pick`. Re-running `inventory` keeps his edits and prints each row as `new`, `same`, `kept` (his edit), or `gone`.

| Class | Meaning | Import | Cleanup |
| --- | --- | --- | --- |
| `app-secret` | The app reads it, sensitive | Yes | Lists the host copy |
| `app-public` | The app reads it, `@public` | Yes | Lists the host copy |
| `host-kept` | The host reads it itself (`CRON_SECRET`, `_VARLOCK_ENV_KEY`), or an integration writes it (Sentry, Better Stack, Blob, Edge Config, KV) | No | Never |
| `ci-only` | Only workflows use it | No | Never |
| `unused` | Nothing reads it | No | Lists it |
| `per-env-override` | Stays on the host for that environment only, such as a site URL on a custom environment with its own domain | No (that env) | Never (that env) |
| `migrate-owner` | The schema owner's URL, which only the migration job reads: `DATABASE_URL_MIGRATE`, and any URL that only `drizzle.config.*` reads. Never in the app schema. Karel sets it by hand, and `verify` checks it is in staging and prod | No | Never |

`pick: preview` or `pick: staging` on a row says which Vercel environment Infisical `staging` takes the value from when `compare` showed them `different`. Without it, `import` prints `conflict` for that name and writes nothing for it.

### How inventory proposes a class

In this order, first match wins:

1. Platform names (`NODE_ENV`, `CI`, `VERCEL_*` system vars, `VARLOCK_*`, `TURBO_*`), schema items with a literal value, and names in `@auditIgnoreKeys(...)` get no row.
2. `DATABASE_URL_MIGRATE`, proposed whenever the repo has a `drizzle.config.*`, and any name that only `drizzle.config.*` reads → `migrate-owner`.
3. `_VARLOCK_ENV_KEY` and `CRON_SECRET` → `host-kept`.
4. `POSTGRES_*` written by the Supabase integration → `host-kept` in every environment, with no op-map line. Supabase writes them in every environment, production included, and marks them Sensitive. The provider comes from the Vercel API: the other names the same integration writes (`SUPABASE_*` or `NEON_*`). Without the API, a `SUPABASE_*` name on Vercel and no `NEON_*` or `PG*` name means Supabase.
5. A per-branch integration name the code reads (Neon's `DATABASE_URL`, `DATABASE_URL_UNPOOLED`, `POSTGRES_*`) → `app-secret` with `staging: host-kept`. Previews keep the per-branch URL, while laptops and CI read dev and prod from Infisical.
6. Another integration-managed name, or any integration name the code does not read → `host-kept`.
7. Only in GitHub → `ci-only`.
8. Nothing reads it and no workflow names it → `unused`.
9. Otherwise `app-public` when the schema marks it `@public`, or its name matches a public pattern, else `app-secret`. Public patterns: `*_CLIENT_ID`, `*_PUBLISHABLE_KEY`, `*_DSN`, `*_URL` (unless the value embeds a user or password, or the name marks a credential: a database or Redis URL, a webhook, a token), `*_PROJECT_ID`, `NEXT_PUBLIC_*`.
10. A `*SITE_URL` or `*APP_URL` set on a custom environment that has its own domain → `per-env-override` there.

**Values that appear in responses or redirects must be `@public`.** An OAuth client ID goes into the sign-in redirect URL. Left sensitive, Varlock's leak prevention blocks the response and sign-in returns 500 while the build passes. `inventory` notes every name that matches a public pattern but is sensitive in the schema.

A row whose class you set, or an earlier inventory set, is kept on a re-run, and its note starts with what inventory would propose now. To take the new proposal, delete the row and run `inventory` again.

It also notes: a Sensitive var on Vercel (needs op-map or a hand-set value), an op-map reference whose 1Password item or field names a different env var (rename the item to the env var's name), a reference that does not resolve, an app value that is also a GitHub secret, a schema name with no host value (local or e2e only, `import` skips it), and a `"use client"` file that reads `process.env` directly instead of the typed env. When the code imports `better-auth`, it adds `BETTER_AUTH_SECRETS`, required, set to `1:<that environment's BETTER_AUTH_SECRET>`, so a later rotation signs nobody out.

## Testing a change to the script

devkit's `tests/secrets-migrate/run.sh` builds a fixture repo, puts stub `infisical`, `vercel`, `op`, `gh`, `curl`, and `varlock` commands on `PATH`, and runs every subcommand, including the failures (the yaml trap, `Production` case, conflicts, Sensitive values, mismatches, the prod refusal). The `infisical` stub reproduces the yaml-wins behaviour. CI runs it, plus `shellcheck -S warning`. `tests/secrets-migrate/education-supply/dry-run.sh <checkout>` runs `inventory` against education-supply's pre-rollout host names and diffs the plan against how that repo ended up.
