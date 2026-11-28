# Step 3: Infisical projects, import, and verify

Karel does this, with `migrate.sh` ([migrate.md](migrate.md)). You read the names-only output he pastes back. Everything here is green before any PR that reads Infisical merges.

## Karel's dashboard steps

Two projects per repo, in the org from the start, because Free roles cannot keep one identity out of one environment ([identities.md](identities.md)):

1. **`<repo>`**: Infisical creates it with `dev`, `staging`, and `prod`. **Delete `prod`.** This is a hard step, not a cleanup: with `prod` gone, a prod write that targets `<repo>` by mistake fails with a 404 instead of landing there silently. Keep `dev` and `staging`, and do not add `preview`. Vercel Preview and a Vercel `staging` custom environment both read `staging`. Without `staging`, the first preview build fails with Infisical 404 `Folder with path '/' in environment 'staging' was not found`.
2. **`<repo>-prod`**: keep `prod` only, and delete `dev` and `staging`.
3. Send you both project IDs. They are not secrets. You put them in `scripts/secrets/migrate.env` and in the schema header.
4. In the repo, run `infisical init` and pick `<repo>`. It writes `.infisical.yaml` (project ID and default environment only), which is committed. `doctor` checks it points at `<repo>`, never `<repo>-prod`.

## The run

In this order. Paste back each command's output.

```sh
scripts/secrets/migrate.sh doctor          # every line ok (warn is fine)
scripts/secrets/migrate.sh compare         # read the `different` lines, add `pick:` rows to the plan
scripts/secrets/migrate.sh import --dry-run
scripts/secrets/migrate.sh import
scripts/secrets/migrate.sh verify          # every line ok, exit 0
```

Then Karel opens `<repo>-prod` → `prod` in the dashboard and confirms the names are there. `verify` reads through a different path than `import` writes and checks project slugs, but the dashboard look is cheap and catches anything the CLI hides.

### What each failure means

| Line | Cause | Fix |
| --- | --- | --- |
| `refused <repo> prod` | `<repo>` still has a `prod` environment | Delete it in the dashboard, rerun |
| `conflict NAME staging` | Preview and `staging` hold different values | Add `pick: preview` or `pick: staging` to that row in `secrets-plan.yaml` |
| `sensitive NAME env` | Vercel hides it and op-map has no line | Add `NAME\|env\|op://…` to `op-map.txt`, or `migrate.sh set NAME`, then rerun |
| `fail NAME prod ... hides it and op-map.txt has no line` (`compare`, `verify`) | Vercel hides it, so nothing proves Infisical holds the same value. A hand-set value counts as unproven | Fill in and uncomment the line `inventory` added to `op-map.txt` (or add the printed one), pointing at the 1Password copy of the value Vercel holds. If 1Password has no copy, ask Karel where the value came from before anything changes: a different value breaks whatever it encrypted. Outside prod this is a `warn` |
| `missing NAME env` | Required, and no source has it | `migrate.sh set NAME` |
| `placeholder NAME env` | Infisical holds the literal `[SENSITIVE]` from an old import | Same as `sensitive`, then rerun `import` for that environment |
| `mismatch NAME env` | Infisical's value differs from the source | Rerun `import` for that environment. If it persists, the value was edited in Infisical on purpose: check with Karel which is right |
| `fail project:<env>` | The ID in `migrate.env` belongs to another project | Fix the ID |

`kept NAME env` is not a failure: Karel set that value by hand, Vercel hides it, and `import` leaves it alone.

### Re-running

Every subcommand is idempotent. `import` creates a missing name and updates one that differs, so rerunning it overwrites Infisical with the host's current value, except `kept` values. Limit a run with `--env prod` (repeatable) or `IMPORT_ENVS="staging prod"`, for example `IMPORT_ENVS=prod scripts/secrets/migrate.sh import` to re-import prod alone.

## Repos that ran the old import script

A repo imported with devkit's old `import-to-infisical.sh` before its per-call project fix (devkit#67) probably has its prod values in `<repo>`/`prod` and an empty `<repo>-prod`. Until that is fixed, the preview and CI identities, which read `<repo>`, can read prod values. Fix it in this order:

1. Copy `migrate.sh` and `lib/` from this skill into `scripts/secrets/`, write `migrate.env`, and delete the old `import-to-infisical.sh`, `read-env-file.mjs`, and `skip-host.txt`. Run `inventory` to get a plan, and carry `skip-host.txt`'s names over as `host-kept`.
2. `migrate.sh import --env prod`. It refuses while `<repo>` has `prod`, which is the point: first look in the dashboard that `<repo>-prod` → `prod` is empty or wrong, then delete `prod` from `<repo>`, then run it.
3. `migrate.sh verify --env prod`, and look at `<repo>-prod` → `prod` in the dashboard.

## Stacking every PR up front

By default each PR waits for its checkpoint. If Karel asks, open PR 1 to PR 4 together as a stack, each based on the one before, with placeholder project IDs (`<project-id>`, `<prod-project-id>`) where his dashboard steps have not happened yet. The identity IDs are already known. The rollout order still holds for merging, so:

- Each PR body lists which of Karel's steps must be done before it merges, and which placeholders it replaces.
- Previews on PR 2 and later fail until three things are done. Name all three in the PR body, so nobody chases them:
  - **`_VARLOCK_ENV_KEY` is not set** on the host. The build fails with `_VARLOCK_ENV_KEY is not set`.
  - **Placeholder IDs are still in the schema header.** The plugin gets an unclear Infisical 500, `{"error":"Find one"}`, from `infisicalBulk()`.
  - **The `<repo>` project lacks the environment the header maps to.** The login works, then the build fails with the 404 above. `doctor` catches this.

## Hand-off

Reply to Karel with: the projects to create, `migrate.env` filled in (in the PR), the op-map lines `inventory` says are needed, and the run above. Success is `verify` exiting 0 for every environment and the names visible in `<repo>-prod` → `prod`. Then stop. This is checkpoint 2.
