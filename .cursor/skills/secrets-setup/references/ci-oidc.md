# Step 5: CI via OIDC (PR 3)

Replace repo secrets in workflows with OIDC logins to Infisical. Most jobs need no secrets at all.

## Jobs that need no real values

Lint, typecheck, unit tests, `varlock audit`, and the `Check` build run on placeholders. They get `APP_ENV: test`, no `id-token` permission, and no Infisical access. `test` loads `.env.test` and turns the bulk fetch off.

**Set `APP_ENV: test` once, at the top of every workflow** (the workflow-level `env:`), with a comment that Varlock reads a run on `main` as production unless `APP_ENV` is set. Then override it only in the jobs that need real values (below). This covers every workflow, including ones that never load the schema today, so a later change cannot pick `github-prod` by accident.

## Jobs that need real values

Run the commands that need values under `varlock run -- <cmd>`. The schema's Infisical plugin logs in with the job's OIDC token, as the identity the header picks (`github-ci`, or `github-prod` in production), and passes values only to that command's process, with its output redacted. This keeps one source of truth for names and validation.

`varlock run` works for any command, not only JS ones, so a job running a non-JS tool sets up Node or Bun, installs the repo's dependencies, and wraps the tool the same way. Do not use `Infisical/secrets-action` or `dmno-dev/varlock-action` for secrets: both export values to the environment of every later step through `$GITHUB_ENV`, and the Varlock action can also emit them as a job output.

Then:

- Give the job `permissions: id-token: write` (plus what it had, such as `contents: read`). Set permissions per job, not for the whole workflow.
- **Override `APP_ENV` in the job's `env:`**: `preview` (or `staging`, which reads the same Infisical `staging` environment) for a job that needs real non-prod values, `production` only in a job that runs in the `production` environment. Without it, Varlock infers `production` from the `main` branch, picks `github-prod`, and the login fails.
- Pin every action to a full commit SHA with the version in a comment, as devkit pins other actions.
- Load only what the job needs, with `varlock run --filter NAME,NAME`. Never write values to `$GITHUB_ENV`, a job output, an artifact, or a cache.
- Run `varlock run` from the folder that holds the schema, so it resolves.

- Keep job ids and names under the baseline CI naming rules. Do not rename a required check without telling Karel.

The migration job is the one exception to "one schema": see Migrations below.

## Migrations

education-supply's first prod rollout broke three ways here:

- Migrations ran as the app's role, which does not own the tables, so `ALTER TABLE` failed with `42501`.
- `drizzle-kit migrate` printed no statement and no Postgres code, only that it failed.
- The prod build went live before the migration finished.

The roles behind each URL, and the SQL that creates them, are in [db-roles.md](db-roles.md).

### The owner's URL: `DATABASE_URL_MIGRATE`

- It holds the direct (unpooled) URL of the role that owns the schema. On Neon that is the database's owner role, not the app's role.
- `inventory` gives it the class `migrate-owner`. It also gives that class to any URL that only `drizzle.config.*` reads, such as education-supply's `DATABASE_URL_UNPOOLED`. `import` skips both.
- Karel sets it by hand in `<repo>` / `staging` and `<repo>-prod` / `prod` with `migrate.sh set DATABASE_URL_MIGRATE --env staging` and `--env prod`. `verify` reports it `missing` until he does.
- **The app schema must not declare it.** `@setValuesBulk` loads only names the schema declares, so leaving it out keeps it out of every build and runtime.
  - Add `@auditIgnoreKeys(DATABASE_URL_MIGRATE)` to the app schema's header, so `varlock audit` accepts the read in `drizzle.config.ts`.
  - `db-check` fails if the schema declares it.
- `drizzle.config.ts` reads `process.env.DATABASE_URL_MIGRATE ?? process.env.DATABASE_URL_UNPOOLED ?? process.env.DATABASE_URL`, so `drizzle-kit generate` and `studio` still work on a laptop. CI never runs `drizzle-kit migrate`.
- **What Free cannot do.** Infisical Free has no per-secret permissions: Viewer reads every secret in a project. So `vercel-preview` can read the staging owner URL, and `vercel-prod` can read the prod one, if code calls Infisical directly instead of going through the schema. Prod's owner URL is still reachable only from `main` builds and jobs in the `production` environment. Hiding it from those too needs Pro's additional privileges, or a GitHub `production` environment secret outside Infisical. Karel decides which.

### The migration job's schema

The job reads the URL through its own schema, `<app>/migrate/.env.schema` (`MIGRATE_SCHEMA` in `migrate.env`). It sits inside the app folder so the Infisical plugin resolves. It has the app schema's `@currentEnv`, `@plugin` and `@initInfisical(...)` lines copied as they are, then one item:

```env
# ...the app schema's header lines, unchanged...
# ---
# The schema owner's URL. Only the migration job reads it.
# @required @sensitive @type=url
DATABASE_URL_MIGRATE=infisical()
```

`db-check` fails when its `@initInfisical(...)` block differs from the app schema's, because the two have to log in the same way.

### The runner

`scripts/secrets/lib/db.mjs` replaces `drizzle-kit migrate`. It applies the pending migrations in one transaction, and records them in drizzle's own table with drizzle's hash, so the two stay interchangeable. It prints one line per migration:

```text
ok 0040_add_price (2 statements)
FAIL 0041_drop_sku statement 3/4: 42501 must be owner of table products
```

It prints the tag, the statement number, the Postgres code and the message. It never prints the URL, and it scrubs the host and password out of connection errors. `migrate.sh db-dryrun` runs the same code with `--rollback`, so the dry run tests exactly what CI will run.

```yaml
migrate:
  name: Run Migrations
  environment: ${{ github.ref == 'refs/heads/main' && 'production' || 'develop' }}
  permissions:
    contents: read
    id-token: write
  env:
    APP_ENV: ${{ github.ref == 'refs/heads/main' && 'production' || 'preview' }}
  steps:
    # checkout and setup, pinned to SHAs
    - name: Run migrations
      working-directory: apps/web/migrate
      shell: bash
      run: |
        set -o pipefail
        bunx varlock run -- node ../../../scripts/secrets/lib/db.mjs migrate ../../../packages/db 2>&1 | cat
```

- **Run it on every push to `main`, without a `paths:` filter.** It takes seconds when nothing is pending (`ok pending nothing to apply`). The deployment check below waits for it on every production deployment, so a push that skips it never goes live.
- Keep the job's `name:`. A Deployment Check matches it by name.

### Gate production on the migration

The goal is that a production deployment gets traffic only after `Run Migrations` is green on the same commit. Karel sets this up once per project:

1. In Vercel, open the project, then Settings, then **Deployment Checks**. Add the GitHub check `Run Migrations` (from the `Database Migrate` workflow) for Production.
2. Leave "Auto-assign Custom Production Domains" on. Vercel then assigns the domains when the checks pass.
3. Push a commit to `main` with no migration. The deployment shows the check pending, then promotes once `Run Migrations` is green.

If the dashboard only offers checks reported through `vercel/repository-dispatch/actions/status`, or the build itself reads the database (prerendering a page that needs the new column), gate the build instead:

- Turn off Git deploys for `main` (`"git": {"deploymentEnabled": {"main": false}}` in `vercel.json`).
- Make a Vercel Deploy Hook for `main`, and keep its URL as a secret on the GitHub `production` environment. It is a CI-only secret, so it stays in GitHub.
- End the migrate job with a step that POSTs to the hook when the migration is green.

Prod then builds only after its migration. Previews and staging keep deploying from Git as before.

## Prod

Anything that touches prod (migrations against prod, deploys, prod smoke tests) runs in a GitHub environment named `production`, and logs in as `github-prod`. That environment's rules depend on how many maintainers the repo has (`identities.md`, "The `production` environment on GitHub").

- Karel creates the `production` environment, limits its deployment branches, and adds himself as required reviewer only when the repo has two or more maintainers. You write the `environment: production` line, and check the settings as Step 6 describes before the repo goes into `github-prod`'s pattern.
- The `github-prod` subject pattern only matches jobs in that environment, so a job without it cannot get the token.
- The environment's stored name must be lowercase `production`, or `github-prod`'s pattern must accept `{production,Production}`. The workflow line matches either, but the token's subject carries the stored case ([identities.md](identities.md#the-production-environment-on-github)).
- Permissions in Infisical attach to the identity, not the job. That is why prod needs its own identity, and why `github-ci` must never have prod access.

## Before merging

- `actionlint` the changed workflows. A cloud session usually cannot install it (the download is blocked). Then say so in the PR body, check that each changed workflow parses (`python3 -c 'import sys, yaml; yaml.safe_load(open(sys.argv[1]))' <file>`), and let the PR's own run be the proof.
- Run the workflow on the PR branch and confirm each job that loads secrets logs in and finds every name it needs (names only in the log). If a login returns 403, ask Karel to run `github/actions-oidc-debugger` in the repo and compare its `sub` and `aud` with the identity's patterns (Step 6).
- The repo secrets the workflows no longer read are the plan's app rows with a `github` column. `cleanup` lists them for Karel once prod is verified. CI-only tooling secrets stay in GitHub and are never listed.

## CI-only tooling secrets

Secrets only workflows use, which the app never reads (a Claude Code token, a Neon API key, a release app's key, a Slack webhook), stay GitHub secrets. If Karel ever moves one to Infisical, the job reads it the same way as above, through `varlock run --filter`, with the name in the schema marked `@auditIgnore`. Never through `Infisical/secrets-action`.
