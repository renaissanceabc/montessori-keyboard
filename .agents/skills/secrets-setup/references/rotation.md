# Step 8: Rotation and cleanup (PR 4 plus a checklist for Karel)

## Runbook

Free has no secret versioning, rotation, dynamic secrets, or audit logs. Write `docs/secrets-rotation.md` with one section per secret in `.env.schema`, sensitive ones first:

- **Where to change it at the provider:** the dashboard page or CLI command, and whether old and new can overlap (for example Stripe rolling keys, a second DB role) so the swap has no downtime.
- **Then update Infisical:** project, environments, name.
- **Then redeploy:** which hosts and environments. Vercel needs a new build, not a restart or an instant rollback, because values are frozen into the build. GitHub jobs read Infisical fresh on their next run.
- **If it goes wrong:** on Pro and above, restore the previous version in the dashboard (or the project's point-in-time recovery), then rebuild. On Free there is no version history, so the old value stays valid at the provider until the new one is proven, and the runbook says where to read it back from.
- **Then revoke the old value** at the provider, once the redeploy is live.
- Who to tell if it is shared with another repo.

Add one section for `_VARLOCK_ENV_KEY`: rotate it only when it leaked. A new key cannot decrypt older builds, so after rotating, instant rollback to an older deploy breaks. Rebuild instead.

Add one section for `BETTER_AUTH_SECRET`, below.

Names and steps only, never values. PR 4 uses `Fixes ENG-xxxx`.

## Changing which secret an environment gets

Better Auth encrypts the private keys in its `jwks` table with `BETTER_AUTH_SECRET`. When an environment starts getting a different value (a rotation, or a migration that imported another value than the host had), the existing `jwks` row cannot be decrypted. Pages still load and the build passes. Sign-in and every token check fail, and the runtime logs say `JWKS decryption failed`. `migrate.sh smoke` fails on that line.

Recovery, by Karel, against that environment's database: `TRUNCATE jwks;`. Better Auth creates a new key on the next request. This signs out only the MCP connectors (OAuth clients holding tokens signed with the old key). They reconnect. Browser sessions stay signed in, since they do not use the JWKS keys.

So a migration must carry each environment's existing value over unchanged. `compare` and `verify` fail a hidden prod `BETTER_AUTH_SECRET` with no op-map line for this reason.

## Rebuild on change

A secret changed in Infisical reaches Vercel only on the next build. If Karel's tier includes Infisical webhooks, he can point a webhook on the project's `prod` environment at a Vercel deploy hook, so a change triggers a rebuild. The deploy hook URL is itself a secret: Karel pastes it into the Infisical dashboard, never into the repo or the thread. Otherwise the runbook's redeploy step does the same by hand.

## Paid tiers

On Pro and above, also:

- Use Infisical's secret rotation for providers it supports (for example Postgres, Stripe, OpenAI), with the rebuild-on-change hook above, so the runtime picks up each rotation.
- Point the runbook at the audit log (30 days on Pro) for who changed or read a secret.

On Advanced and above, also:

- Use dynamic DB credentials for CI migrations and laptop scripts, through `infisical run` or the CI login. Never put them in a frozen build (Step 4).

On Enterprise, turn on approval policies for the `-prod` project, so a change to a prod secret needs Karel's approval.

Ask before assuming the tier. Free is the default.

## Cleanup

Karel deletes the host copies with `migrate.sh cleanup`. You never delete anything. It lists, per environment, the exact `vercel env rm NAME <env> --yes` commands for the plan's `app-secret`, `app-public`, and `unused` rows that Vercel still has, and the `gh secret delete` commands for GitHub copies of app secrets. It never lists `host-kept`, `ci-only`, or `per-env-override` rows, or a name an integration writes. `--apply` runs the Vercel ones after Karel types the environment's name at the prompt. The GitHub lines are printed only, and Karel runs them himself once PR 3 is merged.

In this order, each only after the path it names has read from Infisical:

1. **Preview and staging** (`cleanup --env staging`), after the preview proof and staging smoke ([runtime-oidc.md](runtime-oidc.md#prove-it-then-promote)).
2. **Development** (`cleanup --env dev`).
3. **Production** (`cleanup --env prod`), after `verify --env prod` and `smoke` on prod are green. `cleanup` refuses prod until `verify` passed for the current `secrets-plan.yaml`. Then the GitHub copies of app secrets, after the PR 3 workflow run logged in and found every name. Then the production rebuild and smoke in runtime-oidc.md.
4. **1Password app items,** only after that rebuild passed. Keep logins, 2FA recovery codes, and Infisical break-glass creds. `cleanup` does not touch 1Password: list the items for Karel.

Have Karel paste each `cleanup` run's output, without `--apply` first. Then report, per stage, what is gone and what stays:

```markdown
Kept on purpose
- Host-kept: CRON_SECRET (Vercel Cron), _VARLOCK_ENV_KEY, NAME (Sentry integration)
- Per-environment override: NEXT_PUBLIC_SITE_URL on staging
- CI-only, GitHub: NAME, NAME

Rotate (found exposed in the audit): NAME, where it was found
```

Leave the thread open until Karel confirms the deletes.
