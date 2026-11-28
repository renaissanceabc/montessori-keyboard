---
name: secrets-setup
description: "Move one repo's secrets to the standard setup: Infisical is the single source of truth, Varlock's .env.schema loads, validates, types, and guards every var, failing the build on a missing or wrong one. A scripted run (migrate.sh doctor, inventory, compare, import, verify, smoke, cleanup) that Karel runs, plus small needs-human PRs, in a fixed order. Use for /secrets-setup, or when asked to move a repo to Infisical or Varlock, or off t3-env."
disable-model-invocation: true
---

# Secrets setup

Move this repo's secrets to the standard setup.

- **Infisical** is the single source of truth for every secret the code reads.
- **Varlock** (`.env.schema`) is the only env layer. It says where each value comes from (Infisical), marks what is sensitive, holds the validation rules, and generates the typed `ENV` the code imports. Its framework integration validates during the build, so a missing or wrong var fails `build`. It also redacts secrets from logs and blocks them from reaching the client bundle.
- **No t3-env.** A repo that has t3-env or a zod env schema moves those rules into `.env.schema` and drops the dependency.

The value-handling half is one script, `scripts/secrets/migrate.sh`, that Karel runs on his laptop. Every subcommand prints names and statuses only, so he pastes its output back to you. The repo half is four small PRs. Both follow [the rollout order](#rollout-order) below, which exists because each step prevents a failure that happened in an earlier rollout.

## Ground rules

These hold for every step. If a step seems to need breaking one, stop and tell Karel.

- **Secret values never go through Claude.** Anything that reads or writes real values is `migrate.sh` or another script Karel runs. See [Values stay out of the session](#values-stay-out-of-the-session).
- **Karel does every dashboard step and every delete.** Never delete a host env var, a GitHub secret, an Infisical environment, or a 1Password item yourself. `migrate.sh cleanup` prints the list. Its `--apply` asks Karel to type each environment's name before it deletes anything.
- **OIDC only.** CI and hosts log in to a machine identity with OIDC. No client secret, no service token, no Universal Auth credentials, no long-lived Infisical token in a host or in GitHub.
- **Two Infisical projects per repo, `<repo>` and `<repo>-prod`, because of the Free tier.** `<repo>` holds `dev` and `staging` and never `prod`. `<repo>-prod` holds `prod` only. Free roles cover every environment in a project, so an identity with Viewer on a project that holds `prod` can read prod. On Pro and above, one project with access scoped to each environment would replace the pair. Test that scoping once before relying on it. A repo that deploys several apps keeps the one pair, with a folder per app ([migrate.md](references/migrate.md#more-than-one-app)).
- **1Password holds human things only:** dashboard logins, 2FA recovery codes, and Infisical break-glass admin creds. Infisical holds every secret code reads. Once the move is done, never keep an app secret in both places.
- **CI-only tooling secrets stay in GitHub.** A credential only workflows use, which the app never reads, stays a GitHub secret: for example `CLAUDE_CODE_OAUTH_TOKEN`, `NEON_API_KEY`, `RELEASE_APP_ID`, `RELEASE_APP_PRIVATE_KEY`, or a Slack webhook for CI alerts. `inventory` classes them `ci-only`, and `cleanup` never lists them. If one ever moves to Infisical, the job reads it through `varlock run` ([ci-oidc.md](references/ci-oidc.md)), never through Infisical's GitHub Action.
- **Placeholders for tests and e2e stay in code,** so unit tests and e2e run with no Infisical access.
- **The schema fetches from Infisical only on a host or in CI,** through OIDC. In `development` and `test` the fetch is turned off. On his laptop, Karel gets real values with `infisical run` under his own login, and nobody else's laptop holds prod credentials.
- **Frozen builds stay encrypted.** Never set `_VARLOCK_ALLOW_PLAINTEXT_FROZEN_ENV`.

Checked against varlock 1.24.0, `@varlock/infisical-plugin` 2.1.3, `@varlock/nextjs-integration` 2.0.0, and the Infisical CLI 0.45.4 and docs as of 2026-11-08. If the repo installs newer versions, read Varlock's skill (`node_modules/varlock/skills/varlock/SKILL.md`) and the changelogs for anything this skill relies on before following it.

## Values stay out of the session

You may run commands that print names only: `vercel env ls`, `gh secret list`, `gh variable list --json name`, and any `migrate.sh` subcommand with `--dry-run`. In a cloud session these CLIs are usually not signed in, so ask Karel to run the command and paste its output.

Never run, and never ask Karel to paste the output of:

- `vercel env pull`, `vercel env run`, or anything that writes a `.env` file with real values.
- `infisical secrets`, `infisical secrets get`, `infisical export` (`infisical sm secrets export`), anything with `--show-values`, and `infisical run -- <cmd that prints env>`.
- `op read`, `op item get`, `op inject` against real items.
- `varlock load` (even with `--agent`), `varlock run`, `varlock printenv`, `varlock reveal`, or a build, against real values. Against placeholders (`APP_ENV=test`) they are fine. `migrate.sh verify` runs `varlock load` itself and prints only names.
- `varlock scan` directly, anywhere. Run it only through `scripts/secrets/scan-build.sh` ([hygiene.md](references/hygiene.md)), which prints names and locations.
- `infisical scan` without `--redact`, with `--report-path`, or through the hook `infisical scan install` writes.
- `printenv`, `env`, `echo $VAR`, or `console.log(env)` anywhere real values are loaded.

If something new needs real values, add it to `migrate.sh` or write a script for Karel instead, and tell him what it prints. If Karel pastes a value into the thread anyway, do not repeat it, tell him which secret to rotate, and add it to the rotation checklist.

## Start: context

Ask once, at the start, only what the repo cannot tell you. Read the repo first: `vercel.json`, `.vercel/`, `.github/workflows/`, `wrangler.*`, `fly.toml`, the README, and existing env files usually answer the hosts question.

1. **Infisical org:** Renaissance or Personal.
2. **Infisical tier:** Free unless Karel says otherwise. It decides the rotation runbook and the identity limit.
3. **Hosts this repo deploys to:** Vercel, GitHub Actions, or other. Name the Vercel team slug and GitHub owner if the repo does not show them. `migrate.sh` covers Vercel and GitHub. Another host needs its own pull step, written the same way.
4. **Where existing values live:** the host's env settings, plus Karel's 1Password for anything the host will not show again (Vercel Sensitive vars).

If Karel does not answer, assume Renaissance, Free, and the hosts the repo shows, and say so in the plan review.

## Tickets and PRs

- Follow the `tickets` skill. The rollout umbrella is ENG-2048 ("Roll out the secrets-setup skill to every repo"), in the Linear project "Infisical secrets manager", with one sub-issue per repo. Use the repo's sub-issue. If it has none, create one under ENG-2048. Each PR uses `Part of ENG-xxxx`. The last one (PR 4) uses `Fixes ENG-xxxx`.
- Follow `git-flow` and `open-pr`. Branch off the repo's integration branch.
- **Every PR from this skill gets `needs-human` and no auto-merge.** These PRs change where secrets come from, what fails a build, and `.github/` workflows. `.env.*` and `.github/` are already guarded paths, but `env.ts`, `next.config.ts`, `scripts/secrets/`, and the docs are not, so add the label on every one.
- Run `verify-before-pr` on each. A PR that changes a build must show `build` passing with placeholders and failing when one required var is removed.

| PR | What | Changes where values come from? |
| --- | --- | --- |
| PR 1 | `scripts/secrets/` (migrate.sh and its config), the Varlock schema and typed `ENV`, t3-env removed, drift cleanup, `varlock audit` in CI, repo tooling fixes | No |
| PR 2 | Infisical plugin and OIDC on the runtime host | Yes, behind a preview deploy |
| PR 3 | CI jobs that need real values fetch them via OIDC | Yes, CI only |
| PR 4 | Rotation runbook | No |

Hygiene ([hygiene.md](references/hygiene.md)) goes into whichever of these PRs it touches. PR 1 to PR 4 may be opened together as a stack ([stacking](references/import.md#stacking-every-pr-up-front)), but they merge only after step 1 of the rollout order is green.

## Rollout order

Do these in order. Each line names the failure it prevents. Tell Karel which step is next in every report.

1. **`doctor` → `inventory` → plan review → `compare` → `import` → `verify`, all green before any PR merges.**
   - `doctor` first: a missing Infisical environment, a `prod` environment left in `<repo>`, the `.infisical.yaml` trap, or a GitHub environment named `Production` instead of `production` each broke a rollout later and more confusingly.
   - `inventory` writes `secrets-plan.yaml`. Review it with Karel before anything is written: a wrong class sends a host-kept value into Infisical, or a public value into a sensitive slot.
   - `compare` before `import`: Preview and `staging` both feed Infisical `staging`, so a value that differs between them must be picked on purpose, not by whichever was read last.
   - Every name Vercel hides needs an `op-map.txt` line. `inventory` adds a commented one to fill in. Without it nothing proves Infisical got the value the host had: education-supply's prod `BETTER_AUTH_SECRET` got another value, and sign-in failed with no build error. `compare` and `verify` fail on it for prod.
   - `verify` reads back through a different path than `import` writes. A check that shares the write path passed while every prod value sat in the wrong project.
   - Merging a PR that reads Infisical before this is green fails every preview with an error that points at the schema, not at the missing values.
2. **Merge the stack. Prove previews read Infisical:** Karel removes one `NEXT_PUBLIC_*` var from Vercel Preview, redeploys, and the page still shows its value. While a host copy exists, the host's value wins over Infisical, so a green preview alone proves nothing.
3. **`migrate.sh smoke https://<staging-domain>`, plus one manual sign-in to staging admin.** Test admin sign-in on staging, never on a preview: Google sign-in cannot work on a preview, because each preview URL is a new origin that the OAuth client does not list as a redirect. On a preview, `smoke` checks only that `sign-in/social` returns a Google URL. A sensitive value in a response or redirect (an OAuth client ID) makes Varlock's leak prevention fail the request at runtime. The build passes and only sign-in breaks. `smoke` also fails on runtime log lines saying `JWKS decryption failed` (the environment got another `BETTER_AUTH_SECRET`, see [rotation.md](references/rotation.md)) or Varlock's leak guard.
4. **Promote, in this order: `db-dryrun` on prod, merge the promotion, migration green, prod build, `smoke`.**
   - Promote develop → staging, then open staging → main (or develop → main in a repo with no staging) and leave it for Karel. He merges the promotion into `main` by hand, because it deploys production. Never enable auto-merge on it. **Create a merge commit** for promotion PRs that touch `.github/`. A squash merge gives develop and main different commits for the same change, so the next promotion re-applies the workflow changes and conflicts.
   - Before the promotion PR into `main` merges, and whenever it carries a migration: `migrate.sh db-check --env prod`, then `migrate.sh db-dryrun --env prod`. Both must be green. `db-check` shows the migration URL logs in as the role that owns the tables, and that `DATABASE_URL` and `DATABASE_URL_READONLY` log in as roles that own nothing ([db-roles.md](references/db-roles.md)). education-supply's migrations ran as the app's role and failed with `42501`. `db-dryrun` applies the pending migrations with the CI runner and rolls back, so a failing statement shows up with its tag, number and Postgres code before prod sees it ([ci-oidc.md](references/ci-oidc.md#migrations)).
   - Karel merges the promotion into `main`. `Run Migrations` runs on that commit. The production deployment waits for it through a Vercel Deployment Check, so the new code never serves traffic against the old schema.
   - Then `migrate.sh smoke https://<prod-domain>`.
5. **If the first prod build fails with exit 137, redeploy without the build cache.** A cloud session cannot deploy prod, so Karel does it in the dashboard: Deployments, the failed production deployment, the ⋯ menu, Redeploy, with "Use existing Build Cache" unticked. education-supply's first prod build was killed this way (out of memory), and the uncached redeploy passed. Do not change code for it first.
6. **`cleanup` for Preview and Development first. Production only after `verify` and `smoke` on prod are green.** `cleanup` refuses prod until `verify` passed for the current plan. Deleting a prod host copy before the prod build has read Infisical takes prod down at the next deploy.

**Create a merge commit** for every promotion PR that touches `.github/`. Say so, in bold, in every message to Karel that mentions a promotion.

## Checkpoints

Stop and wait for Karel at each of these. Do not start the next step on silence.

1. **Plan review, after `inventory`.** Report the plan by class, the notes that need a decision, and what `doctor` flagged. Wait for a go-ahead, and for Karel's edits to `secrets-plan.yaml`.
2. **Before any PR merges.** Karel has created the two Infisical projects, run `import`, and `verify` is green for every environment, and he has seen the names in `<repo>-prod` → `prod` in the dashboard.
3. **Before production.** The preview proof (step 2) and staging smoke (step 3) passed. Karel sets the Production `_VARLOCK_ENV_KEY` and identity access. `db-check` and `db-dryrun` on prod are green, and the Deployment Check for `Run Migrations` is set up.
4. **Identities, before the preview proof.** Karel adds the repo to the four shared identities' patterns and gives them Viewer on the repo's two projects ([identities.md](references/identities.md)). If a subject pattern cannot express what the repo needs, stop and tell him. There is no room for a fifth identity on Free. **Commit the project and identity IDs in the schema header.** They are not secrets.
5. **Before any deletion.** Karel runs `cleanup` himself, environment by environment, in the order above.

## Steps

Read each reference when you reach its step, not before. [run-sheet.md](references/run-sheet.md) is the one-page version for Karel: give it to him at the start.

1. **Inventory and plan.** Copy the script, fill in `migrate.env`, have Karel run `doctor` and `inventory`. [migrate.md](references/migrate.md) (the script) and [audit.md](references/audit.md) (what to look at in the code and the plan).
2. **Varlock schema and repo tooling (PR 1).** No change to where values come from. [varlock-schema.md](references/varlock-schema.md).
3. **Infisical projects, import, and verify.** Karel runs it. [import.md](references/import.md).
4. **Runtime host via OIDC (PR 2), preview proof, smoke, and promotion.** [runtime-oidc.md](references/runtime-oidc.md).
5. **CI via OIDC (PR 3).** [ci-oidc.md](references/ci-oidc.md).
6. **Identities.** Dashboard, shared across all of Karel's repos. [identities.md](references/identities.md).
7. **Leak prevention and hygiene.** In the PRs above. [hygiene.md](references/hygiene.md).
8. **Rotation and cleanup (PR 4, plus `cleanup` for Karel).** [rotation.md](references/rotation.md).
9. **Database roles.** `migrate`, `app` and `readonly`, the SQL Karel runs, and the URL names. [db-roles.md](references/db-roles.md).

## After the move: a new var

`scripts/secrets/migrate.sh add NAME [--public] [--required]` adds the schema line, a `.env.test` placeholder, and the e2e env entry, runs `varlock codegen`, and lists the install scripts that need it. Then Karel runs `migrate.sh set NAME`, which prompts for each environment's value with echo off. Mark it `--public` if its value ever appears in a response, a redirect, or the client.

## Report to Karel

After each checkpoint, reply with: what changed (PR links), what Karel runs or does now (in the run sheet's order, with what to paste back), and what is next. Keep repo changes and Karel's steps in separate lists.

## Related

- ENG-2048 is the repo-by-repo rollout this skill serves, with one sub-issue per repo. ENG-2031 (education-supply) was the first, and `migrate.sh inventory` reproduces its end state (devkit `tests/secrets-migrate/education-supply/`). ENG-1871 proves Infisical plus Varlock end to end. ENG-1854 holds the project and environment layout.
- `scripts/` in this skill holds `migrate.sh`, its `lib/` helpers, `migrate.env.example`, and `op-map.txt`. devkit tests it end to end against stub `infisical`, `vercel`, `op`, and `gh` commands (`tests/secrets-migrate/run.sh`).
- `security-audit` covers wider secret exposure. Run it if the audit finds a committed secret.
