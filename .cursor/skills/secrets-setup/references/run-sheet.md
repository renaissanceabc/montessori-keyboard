# Karel's run sheet

One page, in order. Run each command from the repo root on your laptop, signed in to `vercel`, `gh`, `op`, and `infisical`. Every command prints names and statuses only, so paste its whole output back to Claude. Never paste a value. Stop at any `fail`, `missing`, `mismatch`, `conflict`, `sensitive`, `placeholder`, or `refused` line and paste it.

**Create a merge commit** for promotion PRs that touch `.github/`.

## 0. Once per laptop

```sh
bun add -g vercel && vercel login
cd <app folder> && vercel link && cd -
```

## 1. Preflight and plan

| # | Do | Paste back |
| --- | --- | --- |
| 1 | `scripts/secrets/migrate.sh doctor` | All of it. Run the `fix:` lines it prints, then run it again until every line is `ok` or `warn` |
| 2 | `scripts/secrets/migrate.sh inventory` | All of it. Claude reviews `secrets-plan.yaml` with you |
| 3 | Edit `scripts/secrets/secrets-plan.yaml` where you and Claude agreed, then `inventory` again | The `kept` lines |

## 2. Infisical projects (dashboard)

| # | Do | Paste back |
| --- | --- | --- |
| 4 | Create `<repo>`. **Delete its `prod` environment.** Keep `dev` and `staging` | Its project ID |
| 5 | Create `<repo>-prod`. Delete `dev` and `staging`, keep `prod` | Its project ID |
| 6 | `infisical init` in the repo root, pick `<repo>` | Nothing. Claude commits the IDs |
| 7 | `scripts/secrets/migrate.sh doctor` | All of it |

## 3. Import and verify

| # | Do | Paste back |
| --- | --- | --- |
| 8 | `scripts/secrets/migrate.sh compare` | All of it. For each `different` staging line, Claude adds `pick:` to the plan |
| 9 | In `scripts/secrets/op-map.txt`, fill in the vault and item on each commented line `inventory` added (one per `todo` line), then uncomment it. Name the 1Password item or field after the env var. Rerun `compare`: no `fail ... hides it` line may remain for prod | The `compare` output |
| 10 | `scripts/secrets/migrate.sh import --dry-run`, then `scripts/secrets/migrate.sh import` | Both |
| 11 | For each `sensitive` or `missing` line: `scripts/secrets/migrate.sh set NAME` (hidden prompt), then `import` again | The `import` output |
| 11a | If the repo has migrations: `scripts/secrets/migrate.sh set DATABASE_URL_MIGRATE --env staging`, then `--env prod`. Paste the direct (unpooled) URL of the role that owns the schema, not the app's role (on Neon, the database owner) | The `set` lines |
| 12 | `scripts/secrets/migrate.sh verify` | All of it. Every line `ok`, exit 0 |
| 13 | Open `<repo>-prod` → `prod` in the dashboard | "names are there" |

## 4. Hosts and identities (dashboard)

| # | Do | Paste back |
| --- | --- | --- |
| 14 | Add the repo to the four identities' patterns, Viewer on `<repo>` (`vercel-preview`, `github-ci`) and `<repo>-prod` (`vercel-prod`, `github-prod`). Then `scripts/secrets/migrate.sh doctor`, and paste any `fix:` subject it prints into the identity | The `doctor` output |
| 15 | `varlock generate-key --plain \| vercel env add _VARLOCK_ENV_KEY --environment preview --sensitive` (Git branch: leave empty), and the same for each custom environment such as `staging` | "done" |

| 15a | If the repo has migrations: Vercel, the project, Settings, Deployment Checks, add the GitHub check `Run Migrations` for Production ([ci-oidc.md](ci-oidc.md#gate-production-on-the-migration)). If GitHub checks are not offered there, say so and Claude switches to the deploy-hook setup | "done", or what the page offers |

## 5. Merge, prove, promote

| # | Do | Paste back |
| --- | --- | --- |
| 16 | Merge the PR stack into the integration branch | Preview deploy link |
| 17 | `vercel env rm <one NEXT_PUBLIC_ name> preview`, redeploy the preview, check the page still shows it | "still shows" or what broke |
| 18 | `export VERCEL_AUTOMATION_BYPASS_SECRET=…` if protected, then `scripts/secrets/migrate.sh smoke https://<staging-domain>`. Then sign in to staging admin by hand. Use staging, not a preview: Google sign-in does not work on previews, where `smoke` only checks that sign-in returns a Google URL | The smoke output, and "admin sign-in ok" |
| 19 | Promote develop → staging, then open staging → main (develop → main with no staging) and leave it unmerged, with auto-merge off. **Create a merge commit** for promotion PRs that touch `.github/` | The PR links |
| 19a | If the main PR carries a migration: `scripts/secrets/migrate.sh db-check --env prod`, then `scripts/secrets/migrate.sh db-dryrun --env prod` | Both. Every line `ok`, and no `FAIL`, for the `db:`, `db:app:` and `db:readonly:` lines |
| 20 | Before the main merge: `_VARLOCK_ENV_KEY` for `--environment production`, then `scripts/secrets/migrate.sh verify --env prod` | The verify output |
| 20a | Merge staging → main by hand, with a merge commit. Wait for `Run Migrations` to go green on that commit. The production deployment goes live after it | The run link |
| 21 | If the first prod build fails with exit 137: in Vercel, Deployments, the failed production deployment, the ⋯ menu, Redeploy, with "Use existing Build Cache" unticked. Claude cannot deploy prod from a cloud session | The new deploy link |
| 22 | `scripts/secrets/migrate.sh smoke https://<prod-domain>`. It also checks the deploy's runtime logs. A `JWKS decryption failed` line means prod now gets another `BETTER_AUTH_SECRET` than before: see [rotation.md](rotation.md) | All of it |

## 6. Cleanup (you do every delete)

| # | Do | Paste back |
| --- | --- | --- |
| 23 | `scripts/secrets/migrate.sh cleanup --env staging`, read the list, then add `--apply` and type `staging` | Both outputs |
| 24 | The same with `--env dev` | Both outputs |
| 25 | The same with `--env prod` (refused until step 20 and 22 are green), then the `gh secret delete` lines it prints, once PR 3 is merged | Both outputs |
| 26 | Redeploy production (not a rollback), then `smoke` it again | All of it |
| 27 | Delete the app-secret items from 1Password that Claude lists. Keep logins, 2FA codes, and break-glass creds | "done" |
