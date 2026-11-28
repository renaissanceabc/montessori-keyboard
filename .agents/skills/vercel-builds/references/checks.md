# Checks

Go in order. The early checks skip the most builds for the least risk. Never put Turbo's cache in the build itself (check 8).

## 1. One ignore step per project, devkit's

- Every project in a monorepo or at the root points `ignoreCommand` at devkit's step. Use the runtime fallback, because a project on Vercel's Bun image has no `node`, and a missing command errors the deploy:

  ```json
  "ignoreCommand": "if command -v node >/dev/null; then node ../../.devkit/vercel-ignore.mjs; elif command -v bun >/dev/null; then bun ../../.devkit/vercel-ignore.mjs; else exit 1; fi"
  ```

  At the repo root, drop the `../../`.
- The repo opts in with a `vercel:` block in `.devkit.yml`, which writes `.devkit/vercel-ignore.json`. Sync never edits `vercel.json`, so wire it by hand.
- A repo-local ignore script (for example `scripts/vercel-ignore.sh`) goes. Before you delete it, diff its rules against devkit's. A path it skips that devkit's step would build goes into `vercel.skip_paths`. A branch it always builds goes into the pull request body as a question for Karel, not into a rule.
- A dashboard Ignored Build Step is overridden by `ignoreCommand`. Ask Karel to clear it so the two cannot disagree later.
- `turbo-ignore` is deprecated. Replace it.

## 2. Vercel's skip-unaffected toggle

On for every project whose Root Directory is a workspace package. It is a dashboard setting, so it is a step for Karel. After rollout, check one commit that touches only one app: the other projects should show no deployment or a CANCELED one, never a READY build.

## 3. Dependencies Turbo cannot see

Turbo and Vercel's skip both trust `package.json`. A dependency missing there is a project that skips when it should build.

- **Alias imports.** A tsconfig `paths` alias into another package (`"@x/ui/*": ["../../packages/ui/src/*"]`) needs no `package.json` entry, so nothing but devkit's step sees it. Add the package as `"workspace:*"` to the app's dependencies.
- **Relative imports across packages** (`../../packages/x/src`). Same fix, then import it by name.
- **Build-time reads outside the app**: `next.config` reading a root file, `transpilePackages`, a content or `data/` folder, a codegen script under `scripts/`. A file under a package is a dependency fix. A root file goes into `turbo.json` `globalDependencies`, so Turbo sees it too; devkit's step already builds on root files.

Find them with a search of each app for imports of every workspace package name and every `../../` path, compared with its `package.json`.

## 4. Root files that build everything

Every `<file> is outside every workspace package` row in the replay builds every project. For each one, decide:

- The build never reads it (editor config, a tool's config, a script only CI runs): add it to `vercel.skip_paths`. Only on evidence: name what reads the file, or search and say nothing does.
- Only one app reads it: move it into that app.
- Every app reads it: leave it. It is a real global input. List it in `turbo.json` `globalDependencies` if it is not there.

## 5. Dependencies an app doesn't use

An app that declares a workspace package or alias it never imports builds on every change to that package. Remove the entry. Check with a search, then a build of the app.

## 6. Lockfile changes

Without `lockfile: turbo` in the `vercel:` block, a lockfile change builds every project. With it, a lockfile-only change builds only when Turbo's dry run at the base and at HEAD shows different external-dependency hashes for the project's build. Check that:

- The repo uses Turbo and the lockfile resolves it (the step runs that exact version), and each project has a `build` task. Otherwise the check can't answer and the project builds.
- The lockfile is a text lockfile (`bun.lock`, not `bun.lockb`). Turbo reads only text lockfiles per package.
- The replay's "Lockfile checks Turbo narrowed" column shows what it would save. Propose `lockfile: turbo` with that number.

## 7. Which branches deploy

`git.deploymentEnabled` can stop branches from deploying at all. Previews are often what a required `Vercel` status check and reviewers rely on, so propose a change here as a question for Karel with what it saves, and never remove previews for pull requests on your own.

For a gated repo, `production: release` in the `vercel:` block builds production only for a Release PR merge. That changes when production ships, so it is Karel's call.

## 8. Builds that still run

Do not route a Vercel build through Turbo's cache, and do not turn on the Vercel Remote Cache for it. Varlock bakes the Infisical values into the bundle at build time, and Turbo's cache key does not see a value that changed in Infisical, so a cache hit can ship a stale secret. The build command stays the app's own (`next build`, or `bun run build` in the project). Turbo's part is deciding whether to build at all, through the ignore step's dry run, which only reads the lockfile and never restores a cache.

If a repo already builds through `turbo run build` on Vercel, say so in the report and propose taking it out, or `cache: false` on the build task, as a question for Karel.

## 9. The required check

Where `Vercel` is a required status, confirm on one pull request that an ignored build reports success. If it does not, the step cannot skip previews in that repo until the ruleset changes, which is Karel's.
