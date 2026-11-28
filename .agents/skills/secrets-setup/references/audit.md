# Step 1: Inventory and plan review

Read-only for you. Karel runs `migrate.sh doctor` and `migrate.sh inventory` ([migrate.md](migrate.md)) and pastes the output. You read the code yourself, then review the plan with him before anything is written. Names only, never values.

Until `scripts/secrets/` is in the repo, Karel runs the script from a devkit checkout with `MIGRATE_ROOT=<repo> MIGRATE_CONFIG=<repo>/scripts/secrets/migrate.env`. Write `migrate.env` for him first, from what the repo shows.

## What the code reads

List every env var the code reads, with the file and line where it is read:

- Schema files: an existing `.env.schema`, t3-env (`createEnv`), zod or valibot env schemas, any hand-rolled `getEnv` helper. Each of these moves into `.env.schema` in Step 2.
- Direct `process.env.X`, `process.env["X"]`, destructuring from `process.env`, `import.meta.env.X`, `Bun.env.X`, `Deno.env.get("X")`.
- `.env.example`, `.env.sample`, `.env.test`, `.dev.vars.example`, and any committed `.env*` file, read names only (below).
- Build and framework config: `next.config.*`, `vite.config.*`, `turbo.json` (`env`, `globalEnv`, `passThroughEnv`), `wrangler.*` (`vars`), `vercel.json`, Dockerfiles.
- CI: every `secrets.*` and `vars.*` in `.github/workflows/`, and `env:` blocks that set a var for a job.
- Scripts in `scripts/`, `package.json`, and seed or migration tooling that read their own vars.

A useful first pass, which prints file, line, and the name only: `rg -n -o "(process\.env|import\.meta\.env|Bun\.env)\.[A-Za-z0-9_]+|(secrets|vars)\.[A-Za-z0-9_]+" --glob '!node_modules'`. Do not print whole matching lines: a hard-coded fallback such as `process.env.KEY ?? "sk_live_…"` would show its value.

### Reading env files

Never `cat`, `Read`, or open an env file, committed or not, and never open a gitignored `.env` or `.env.local` at all. A committed `.env*` file may hold a real value, which is a finding in itself. Read committed ones with a command that prints the name and the shape of the value, never the value:

```sh
awk -F= '/^[A-Za-z_][A-Za-z0-9_]*=/ { v = substr($0, index($0, "=") + 1); s = (v == "" ? "empty" : (v ~ /placeholder|example|changeme|xxx/ ? "placeholder" : "set, " length(v) " chars")); print FILENAME ": " $1 " (" s ")" }' .env.example
```

A committed name marked `set` that is not obviously fake goes in the report as a possible committed secret. Check it with Infisical's pattern scanner, `infisical scan --redact --no-color` (history included), which prints `REDACTED` in place of each match. Never pass `--report-path`, since the report file keeps the secrets. If anything is found, run `security-audit` and put the name on the rotation list.

## What each host has

`inventory` gathers this, so do not ask Karel for `vercel env ls` or `gh secret list` by hand. It covers every Vercel environment including custom ones (`staging`), integration markers, custom domains, GitHub repo and environment secrets and variables, workflow references, and each op-map line. Another host (Cloudflare `wrangler secret list`, Fly `fly secrets list`) is not covered: list its names by hand and add them to the plan.

Check its proposed classes against the code, especially:

- **host-kept:** an integration writes the value (Neon or Supabase per-preview DB URLs, a Vercel Blob store, Sentry, a Marketplace store), or the host itself reads it (Vercel Cron reads `CRON_SECRET` for its bearer header, so it stays on Vercel even though the code reads it too). Mark such schema items `@auditIgnore` with a one-line reason when the code does not read them.
- **ci-only:** GitHub secrets only workflows use. They stay in GitHub (SKILL.md ground rules).
- **per-env-override:** a value that must differ on one host environment and that Infisical's environment layout cannot express, such as `NEXT_PUBLIC_SITE_URL` on a `staging` custom environment with its own domain.
- **app-public:** anything whose value appears in a response, a redirect, or the client. Public patterns are a hint, not proof: check how the code uses each one.

## Drift

Flag each of these:

- Names in `.env.example` that nothing reads.
- `process.env` reads with no schema entry.
- Schema entries nothing reads.
- Names the host has that nothing reads, and names the code reads that no host has.
- Validation that is skipped in CI or builds, for example `skipValidation: !!process.env.CI` or `SKIP_ENV_VALIDATION` set in a workflow or on the host.
- Public vars (`NEXT_PUBLIC_*`, `VITE_*`, `PUBLIC_*`) that hold a secret.
- Standing prod credentials on laptops: a README that says to copy prod values, scripts that read prod creds from `.env`. Ask Karel whether his local `.env` holds prod values, rather than opening it.
- Any committed secret. If you find one, do not print it. Name the file and line and put it on the rotation list.

## Report

Reply to Karel with a short report and wait for a go-ahead. Use these sections:

1. **Doctor.** Each `fail` line with its fix, or "all ok".
2. **Plan.** Counts per class, then only the rows that need his decision: notes, `different` rows from `compare` that need a `pick`, Sensitive vars with no op-map line, names to rename in 1Password, and any class you disagree with. Point at `secrets-plan.yaml` for the rest.
3. **Drift.** One bullet per finding, with the fix you plan.
4. **Next.** Repo changes (PR 1 to PR 4, one line each) and Karel's steps, in [run-sheet.md](run-sheet.md) order.
5. **Shared identities.** On a first rollout, one paragraph on what sharing the four identities costs ([identities.md](identities.md#what-sharing-costs)). Also flag anything that will not match the identity patterns: a repo created after July 15, 2026 (immutable GitHub subjects), a Vercel project in global issuer mode, a custom Vercel environment other than `staging`, a GitHub environment named other than `production` in lowercase, or a workflow that runs on `main` without setting `APP_ENV`.
6. **Open questions.** Only what blocks the plan.

Then stop. This is checkpoint 1.
