# CI jobs

Review CI for short jobs that can run in parallel, runs that start a runner only to decide nothing, and checks that are red so often nobody reads them. GitHub Actions, Blacksmith, and similar runners bill each job rounded up to the next minute, so a 10 second job costs a full minute.

Judge a change by pull request cycle time first (open to merge) and billed minutes second. A change that saves minutes but makes pull requests wait longer is a regression.

## Measure first

Run `node <this skill>/scripts/measure.mjs --out ci-baseline.md` from the repo. It writes, per workflow, runs, failure and cancel counts, wall and queue time, and billed minutes (each job rounded up), plus open-to-merge time for merged pull requests. The Actions usage API does not cover Blacksmith, so this is the bill to compare against. Keep the file out of the commit and put its tables in the pull request body as the before numbers.

Read it for:

- The workflows with the biggest share of billed minutes. Start there.
- A workflow that fails or is cancelled on most runs. Fix it or delete it: a check that is always red teaches people to ignore red.
- How much of cycle time CI is. When CI takes a minute and pull requests wait hours for a merge, faster CI will not move cycle time. Say so and stop.

## Find

Read every file in `.github/workflows/`. For each job, note its steps and how long it takes. `gh run list --limit 5` and `gh run view <id> --json jobs` give real durations.

Look for:

- Several short jobs (lint, typecheck, format, unit tests, schema checks) that each pay for a checkout, an install, and a rounded-up minute.
- One job that runs short checks one after another, so wall-clock time is the sum of the checks.
- A matrix that fans out small work, for example one job per package when each finishes in seconds.
- An install with no cache, which every job repeats.
- No `concurrency` with `cancel-in-progress`, so a new push leaves the old run billing.
- A job that starts only to decide: it echoes, exits 0, or checks a condition, then stops. The decision belongs in the job's `if:`, where a skipped job takes no runner.
- A pass-through job on drafts. A draft cannot merge, so a pending check does no harm there, and `ready_for_review` runs the real check.
- A dispatch after merge "in case push didn't fire". A merge by a person or an App token fires push, so the dispatch only duplicates that run, and in a shared concurrency group it can cancel it, leaving a cancelled required check on the tip. Checking for an existing run first doesn't help: the push run is often not listed yet. Only a merge made with `GITHUB_TOKEN` skips push, so gate the job on `github.event.pull_request.merged_by.login == 'github-actions[bot]'`.
- Work a later stage repeats. A promotion pull request's head is the integration branch's tip, which already passed; a push to `main` that only merges tested commits does not need the suite again. Run each check once, at the stage that gates it.
- A cache that does not earn its restore time. Time a cold install or build against a cache restore before keeping it. A remote build cache that never hits (task inputs hash every file, or nothing writes to it) is pure overhead.

## Fix

Put short checks in one job and run them in parallel inside it. Each check prints under its own name, and the step fails if any check fails:

```yaml
- name: Checks
  shell: bash
  run: |
    set -u
    declare -A pids
    for check in lint typecheck test; do
      (bun run "$check" > "$check.log" 2>&1) &
      pids[$check]=$!
    done
    status=0
    for check in "${!pids[@]}"; do
      if wait "${pids[$check]}"; then echo "ok   $check"; else echo "FAIL $check"; status=1; fi
      echo "::group::$check"; cat "$check.log"; echo "::endgroup::"
    done
    exit $status
```

If the repo already uses a task runner that runs tasks in parallel (turbo, nx, a `run-p` script), use that instead.

- Keep a long job (build, e2e, a test suite over about a minute) as its own job, so it runs beside the merged short job.
- Cache the package install (`setup-bun`, `setup-node` cache, or `actions/cache` keyed on the lockfile).
- Add `concurrency` with `cancel-in-progress: true` on pull request workflows.
- Set `timeout-minutes` on every job.

## Leave alone

- A split that branch protection depends on. A required status check is named after the job, so merging jobs breaks it. Rename the required check in the same change, or keep the job name. Tell Karel either way.
- Jobs that need different runners, permissions, or secrets.
- A matrix across operating systems or runtime versions that tests real differences.
- A filter on a required check. A job skipped by `if:` counts as passed for a required check, so a skipped run on the same commit hides an earlier failure. Skip a required check only where the pull request cannot merge anyway, such as a draft, and never on labels or edits.
- Test selection (running only the tests a change affects) while the full suite takes under a few minutes. A selector adds risk and upkeep to save seconds. When a suite is big enough, the selector widens to the full suite whenever a dependency is unknown, and the integration branch and promotions keep the full suite. Never let a learned or statistical model skip a test.

Workflow changes are under `.github/`, a risky path. Leave auto-merge off.

## Verify

Run `actionlint`. Compare wall-clock time and the count of billed jobs on the pull request's run against a recent run on the integration branch, and put both numbers in the body.

Seven days after the change merges, run `measure.mjs` again with `--days 7` and post the after numbers on the ticket. Revert a change that made cycle time worse, even if it saved minutes.
