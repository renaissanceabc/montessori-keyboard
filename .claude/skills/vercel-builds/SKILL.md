---
name: vercel-builds
description: Review a repo's Vercel projects and stop builds that cannot change what ships. Measures builds per project, replays recent commits through devkit's ignore step (with its optional Turbo lockfile check), finds the gaps (repo-local ignore scripts, undeclared workspace deps, root files that build everything, lockfile bumps), and tightens them behind a checkpoint. Use when asked to cut Vercel builds or build minutes, review or fix an Ignored Build Step or ignoreCommand, or add a Vercel project to a monorepo.
---

# Vercel builds

A Vercel project should build only when a commit can change what it ships. Measure what each project builds today, replay recent history through the rules, fix what makes a project build for nothing, and prove the new skips with numbers.

The result is one pull request in the repo, a list of dashboard changes for Karel, and before and after numbers.

## How a commit is judged

Three layers, cheapest first. Keep all three.

1. **Branches.** `git.deploymentEnabled` in `vercel.json` decides which branches deploy at all. A branch that never deploys costs nothing.
2. **Vercel's "skip unaffected projects"** (Settings, Build and Deployment, Root Directory). Vercel decides before queueing, so a skip takes no build slot. It reads the workspace graph and the lockfile, but any file outside every workspace package counts as a change to every project.
3. **devkit's ignore step**, `.devkit/vercel-ignore.mjs` as the project's `ignoreCommand`, from the `vercel:` block in `.devkit.yml`. It drops docs, agent, CI, tooling and test files, walks the workspace graph including tsconfig `paths` aliases, skips an empty diff, and finds a branch's fork point inside Vercel's shallow clone. With `lockfile: turbo`, a lockfile-only change builds only when Turbo's dry run (the repo's own Turbo version, at the base and at HEAD) shows the project's external dependencies changed. Production, `main` and release PR previews always build. It runs in a build container for a few seconds, and any error builds.

Turbo is the source of truth for the graph, and only for deciding whether to build. Never add Turbo's cache to the Vercel build itself: Varlock bakes Infisical values into the bundle, and a cache hit could ship a stale secret. A dependency Turbo cannot see is a dependency Vercel's skip cannot see either, so most fixes go into `package.json` and `turbo.json`, not into ignore rules.

## Rules

- A wrong skip ships stale code to production and nobody notices. When in doubt, build. Never add a skip rule the replay has not shown to be safe on real commits.
- Do not change a Vercel project's dashboard settings, deploy, redeploy, promote, or cancel a deployment, even though the Vercel connector can. Write the exact steps and Karel makes them.
- Secret values never go through you. Do not run `vercel env pull` or read build env values. `vercel-settings.sh` prints only build settings.
- Replace a repo's own ignore script with devkit's step. Two scripts drift, and only devkit's is tested and synced.

## Scripts

| Script | Does | Who runs it |
| --- | --- | --- |
| [simulate.mjs](scripts/simulate.mjs) | Replays the last N first-parent commits of a branch through the repo's ignore step, per project, with and without `lockfile: turbo`, and groups the reasons each commit builds or skips | You, from the repo root after `bun install` |
| [vercel-settings.sh](scripts/vercel-settings.sh) | Prints Root Directory, the skip-unaffected toggle, a dashboard Ignored Build Step, and the build and install commands for each project | Karel, signed in to the Vercel CLI. The connector does not return these fields |

## Steps

1. **Ticket.** Follow the `tickets` skill. One ticket covers the review and the repo's pull request.
2. **Inventory.** List the repo's Vercel projects with the Vercel connector (`list_projects` with the repo URL). For each, record its Root Directory and every `vercel.json` key that decides builds: `ignoreCommand`, `buildCommand`, `installCommand`, `git.deploymentEnabled`. Ask Karel once to run `vercel-settings.sh` with the project names, and keep going while he does.
3. **Measure.** For the last 30 days per project, from `list_deployments`: deployments by state (READY, ERROR, CANCELED), and build minutes from `buildingAt` to `ready`. Then run `simulate.mjs` on each branch that deploys (the integration branch, and `main` with `--production`). If the repo has no `.devkit/vercel-ignore.mjs` yet, pass `--script` with a copy of devkit's `baseline/vercel/vercel-ignore.mjs`. These are the before numbers.
4. **Find the gaps.** Read [checks.md](references/checks.md) and go through it in order. The replay's reason table tells you where to look: every `<file> is outside every workspace package` row is a root file that builds every project.
5. **Checkpoint.** Post the before numbers, the gaps, and the changes you propose, each with the commits it would skip, before you change anything. Wait for Karel's go. A new skip rule changes what reaches production.
6. **Apply.** One pull request in the repo: the `vercel:` block in `.devkit.yml`, each project's `ignoreCommand`, deleted repo-local ignore scripts, `package.json` and `turbo.json` fixes. Re-run `simulate.mjs` with `--config` before you push, for the after numbers. Dashboard changes go in the pull request body as steps for Karel.
7. **Verify after the merge.** Check the first deployments on each project. A skipped one is CANCELED with a `vercel-ignore: skipping ...` line in its build log, and its required `Vercel` status still passes. A dependency change still builds every project that uses it.

## Pull request

Follow `open-pr`. Title it like `ci(vercel): build only affected projects (ENG-xxxx)`. Put the before and after table in the body, and the dashboard steps under a heading of their own. Add `needs-human` and leave auto-merge off: a skip that is wrong drops a deploy.

## Report

Lead with builds per week before and after, per project, and the build minutes that saves. Then list each change with the commits it skips, the dashboard steps Karel still has to make, and anything you chose not to skip and why.
