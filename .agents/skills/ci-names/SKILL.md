---
name: ci-names
description: Use before adding or renaming a GitHub Actions workflow, job, or status check, so names stay consistent and required checks keep matching the branch ruleset.
---

# CI names

A required status check is named after the job, so renaming a job breaks the ruleset that requires it. Follow these names when you add or change a workflow.

- A workflow `name:` is a short noun in sentence case: `CI`, `Policy`, `Claude review`, `Release`, `Promote`, `Develop red`. The file is its kebab-case form, such as `ci.yml`.
- A job id is lowercase kebab-case. A job `name:` is that id in Title Case, such as `db-tests` named `DB Tests`. Always set `name:`, because it is what the checks list and the ruleset show.
- The pull request gate is one job named `Check` in `CI`. A long job (`E2E`, `Smoke`, `Build`, `DB Tests`) keeps its own name.
- devkit's checks are `Policy / Policy`, `Review / Claude Review`, and `Release / Release Please`. Promotion guards are `From Develop` and `Staging Green`. `Promotion Hold` labels a promotion into `main` `needs-human` and keeps its auto-merge off. The develop failure job is `Develop Red`.
- The integration branch requires `Check`, pinned to GitHub Actions.

Before renaming a required check, tell Karel. The ruleset has to change in the same step, and only Karel changes rulesets. Do not rename first and fix the ruleset after: every open pull request waits on a check that no longer reports.
