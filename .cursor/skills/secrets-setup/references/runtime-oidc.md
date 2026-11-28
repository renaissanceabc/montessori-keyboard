# Step 4: Runtime host via OIDC (PR 2)

## Schema header

Add `@varlock/infisical-plugin` as a dependency and load every value in one bulk call through OIDC, so no client secret exists anywhere. One header serves Vercel builds, GitHub Actions, and local runs:

```env-spec
# @currentEnv=$APP_ENV
# @plugin(@varlock/infisical-plugin)
# @initInfisical(
#   projectId=if(forEnv(production), <prod-project-id>, <project-id>),
#   environment=remap($APP_ENV, production, prod, preview, staging, staging, staging, dev),
#   identityId=ifs(
#     and(eq($VARLOCK_PLATFORM, "Vercel"), forEnv(production)), 07371204-f858-4069-a271-9b58533f687c,
#     eq($VARLOCK_PLATFORM, "Vercel"), 7d4a4c33-c8cd-4bbb-b06e-0e12a3111989,
#     forEnv(production), ad6d0817-678b-4048-9e45-39a362f81b8a,
#     1b91fd63-533d-4913-aa05-8acc29fac284
#   )
# )
# @setValuesBulk(infisicalBulk(), enabled=not(forEnv(development, test)))
# ---
# @public @type=enum(development, preview, staging, production, test)
APP_ENV=$VARLOCK_ENV
```

- Vercel Preview and a Vercel `staging` custom environment both read the Infisical `staging` environment. There is no Infisical `preview` environment (Karel's call). On Free, `vercel-preview` reads every environment in `<repo>` anyway, so a split buys no isolation, only duplicate values.
- `<project-id>` is the repo's `<repo>` project and `<prod-project-id>` its `<repo>-prod` project (Step 6). The project IDs and the four identity IDs are not secrets. Commit them.
- The identity IDs above are the four shared identities in the Renaissance Infisical org (`vercel-prod`, `vercel-preview`, `github-prod`, `github-ci`, in that order; see [identities.md](identities.md)). Use them as they are. Only the two project IDs change per repo. A repo in another Infisical org (Personal) has its own identities, so ask Karel for those.
- `APP_ENV` comes from Varlock's `VARLOCK_ENV`, which reads `VERCEL_ENV` on Vercel and detects test runners. Mark it `@public`. Otherwise Varlock treats it as sensitive and warns that it collides with `VARLOCK_ENV`.
- `infisicalBulk()` does not run in `development` or `test`. Local runs and unit tests never call Infisical, and without that guard they fail with "OIDC auth configured but no token available".
- `@setValuesBulk` sets only names the schema declares. Unknown names in Infisical are skipped. Leave `createMissing` off, so the schema stays the full list.
- **GitHub Actions infers `production` from a `main` branch.** That would select `github-prod` in a normal job and fail the OIDC login. Every workflow sets `APP_ENV` explicitly (Step 5).
- Never add `clientId` or `clientSecret`. If OIDC cannot work, use the fallback below, not Universal Auth.
- Do not set `cacheTtl` on the plugin for hosts or CI. Each build should read Infisical fresh.
- In a monorepo that deploys more than one app (separate Vercel projects), keep one project pair per repo with a folder per app, and point each app's schema at its own: `infisicalBulk(path="/api")`. `migrate.sh` writes and reads each app's folder when its config sets `INFISICAL_PATH=/api` ([migrate.md](migrate.md#more-than-one-app)). A value two apps share, such as a secret they sign calls to each other with, is in each folder. A bulk load reads one folder, and `compare` checks each copy against its own Vercel project.

Verified with varlock 1.24.0 against a local stub of the Infisical API: Vercel production logs in as `vercel-prod` and reads `<prod-project-id>`/`prod`, Vercel preview logs in as `vercel-preview` and reads `<project-id>`/`staging`, a GitHub job with `APP_ENV=production` uses `github-prod` and the prod project, a GitHub feature branch uses `github-ci` and `staging`, and `test` loads `.env.test` with no network call.

## Local development

Karel runs the dev server under his own Infisical login, for example `infisical run --env=dev --watch -- bun dev`. The values arrive as process env, which wins over the schema, and Varlock still validates, types, and redacts them. `--watch` restarts the server when a dev secret changes.

- Commit `.infisical.yaml` from `infisical init`, pointing at `<repo>` with `dev` as the default. It holds only the project ID and default environment, and is safe to commit. A laptop script that needs prod cannot just pass `--projectId=<prod-project-id> --env=prod`: with a user login, CLI 0.45 takes the project from the nearest `.infisical.yaml` and ignores `--projectId`, so from inside the repo it reads `<repo>`, which has no `prod`, and fails with a 404. Use `scripts/secrets/with-prod.sh -- <command>` from this skill instead: it runs the CLI from a temp folder holding its own `.infisical.yaml` for `<repo>-prod`, then runs the command in your folder. Infisical CLI 0.45 calls the command `infisical secrets-manager run` (alias `infisical sm run`), and `infisical run` still works.
- A value that only Karel needs to differ locally is an Infisical personal override (`--type=personal`), not a `.env.local` file.

## Vercel with Next.js

- Wire `@varlock/nextjs-integration`: the `@next/env` override in the root `package.json` (`overrides`, or `resolutions` or `pnpm.overrides` for those package managers), and `varlockNextConfigPlugin()` in `next.config.ts`. It needs Node 22 or later. Confirm the build log shows the varlock banner, and that `node_modules/@next/env/package.json` names `@varlock/nextjs-integration`.
- On Vercel, `freezeIntoBundle: 'auto'` (the default) resolves at `next build` and freezes the values into the server output, encrypted. The Vercel OIDC token exists at build time, and functions never fetch at boot. Do not design for boot-time fetching.
- The host keeps only `_VARLOCK_ENV_KEY`, one per environment, for Preview and Production only. Development does not need it, because laptops never use a frozen build. It must be a real Vercel env var, set for build and runtime. The key goes straight from the generator into Vercel, and you never see it.
- The Vercel CLI is often not installed. Before the key commands, Karel runs `bun add -g vercel`, then `vercel login`, then `vercel link` in the app folder. `migrate.sh` needs `vercel` on `PATH` too, and `doctor` checks it.
- Karel sets the key with `varlock generate-key --plain | vercel env add _VARLOCK_ENV_KEY --environment preview --sensitive`, then the same with `--environment production`. Vercel CLI 65 deprecates the positional environment, so always pass `--environment`.
- For Preview, the CLI asks for a Git branch. Leave it empty, so the key covers all branches.
- Vercel does not allow `--sensitive` for Development. If a repo ever sets a Development var this way, drop the flag there.
- A frozen build fails without the key. That is the desired failure. Never set `_VARLOCK_ALLOW_PLAINTEXT_FROZEN_ENV`.
- Prove the encryption: `grep -r 'varlock:v1:' .next/server` finds the encrypted blob in a build made with a placeholder key.
- Rotating a secret takes effect on the next build, not on a restart. A changed `_VARLOCK_ENV_KEY` cannot decrypt older builds, so rollback to them breaks. Keep the key stable.

## Other hosts

- **Vite-based SSR** (Astro, SvelteKit, Nuxt, TanStack Start): set `ssrInjectMode: 'resolved-env'` and add `@encryptInjectedEnv` to the schema header. These integrations inject plaintext unless told otherwise.
- **Cloudflare Workers:** deploy with `varlock-wrangler deploy`. It uploads the encrypted env and its key as secret bindings, and there is nothing for Karel to set.
- **No framework integration** (Hono, Elysia, Fastify, a worker process): run `varlock freeze` during the host's build step, ship `.varlock-frozen-env` in the artifact (gitignore it), and set `_VARLOCK_USE_FROZEN_ENV=1` and `_VARLOCK_ENV_KEY` at runtime. Mark a value the platform assigns per instance, such as `PORT`, `@dynamic=boot`.
- Freezing captures short-lived credentials too, so a dynamic secret (Step 8) never goes into a frozen build.
- Anything else: read the Varlock integration guide for that host first, and say in the PR body which pattern you used.

## Turborepo

Turbo's strict env mode passes a task only the vars `turbo.json` lists. Add to `globalPassThroughEnv` (or `globalEnv` where the value should bust the cache): `APP_ENV`, `VERCEL`, `VERCEL_ENV`, `VERCEL_OIDC_TOKEN`, `CI`, `GITHUB_ACTIONS`, `ACTIONS_ID_TOKEN_REQUEST_URL`, `ACTIONS_ID_TOKEN_REQUEST_TOKEN`, and `_VARLOCK_ENV_KEY`. Without them Varlock guesses the wrong environment or finds no OIDC token.

## Prove it, then promote

This is steps 2 to 6 of the rollout order in SKILL.md. Process env wins over the bulk values: while a host var with the same name exists, the deploy uses the host's copy, and a working preview proves nothing about Infisical.

1. Karel sets `_VARLOCK_ENV_KEY` for Preview and the custom environments, and gives `vercel-preview` Viewer on `<repo>` (Step 6). `migrate.sh verify` is green for `dev` and `staging`.
2. Merge the stack into the integration branch. The preview build log must show Varlock's bulk load from Infisical (names, not values) and the frozen-env line.
3. **Preview proof.** Karel removes one `NEXT_PUBLIC_*` var from Vercel Preview (`vercel env rm NAME preview`), redeploys the preview, and checks the page still shows its value. That value can only have come from Infisical.
4. **Staging smoke.** `migrate.sh smoke https://<staging-domain>`, with `VERCEL_AUTOMATION_BYPASS_SECRET` exported if the deploy is protected. Every line `ok`. Then Karel signs in to staging admin once by hand. A `sign-in` 500 almost always means a value in the redirect is sensitive in the schema: mark it `@public`.
5. **Promote** develop → staging → main through the repo's promotion PRs. Karel merges the promotion into `main` by hand, and auto-merge stays off on it. **Create a merge commit** for any promotion PR that touches `.github/`, never a squash. Before production, Karel sets the Production `_VARLOCK_ENV_KEY`, gives `vercel-prod` Viewer on `<repo>-prod`, and `migrate.sh verify --env prod` is green.
6. **If the first prod build fails with exit 137,** Karel redeploys it without the build cache: Vercel's Redeploy with "Use existing Build Cache" off, or the deployments API with `forceNew=1`. Do not change code for it first.
7. **Prod smoke.** `migrate.sh smoke https://<prod-domain>`, plus the app's health check and one real flow that uses a secret (sign-in, a payment page, a DB read). Report the deploy link. This is checkpoint 3.
8. **Cleanup** (Step 8): Preview and Development first, then Production. After Karel deletes the Production copies, trigger a production rebuild (a redeploy of the current commit, not an instant rollback or a promote of an old build) and smoke it again. Until then the cutover is not proven, because the running build still holds values frozen from the old copies.

## Fallback

If Vercel OIDC to Infisical does not work, fall back to Infisical's Vercel secret sync. Tell Karel what failed first, with the error. Karel sets up the sync in the Infisical dashboard. PR 2 then keeps `.env.schema` without the plugin, and the synced names become `host-kept` in the plan, so `cleanup` never lists them.
