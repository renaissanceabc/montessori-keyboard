---
name: git-flow
description: Branch, commit, and release rules for a renaissanceabc repo. Use when creating a branch, committing, tagging, or deciding where a change lands.
---

# Git flow

Integration work goes to the repo's integration branch (`develop`, or `main` when that is the only branch). `main` is what release-please tags.

Commit titles are Conventional Commits: `feat`, `fix`, `perf`, `revert`, `refactor`, `docs`, `style`, `test`, `build`, `ci`, `chore`.

Do not push tags. release-please does that, and on devkit it also moves the `v1` tag.

Do not merge a pull request that touches `.github/` or another risky path. Karel merges those. There is no merge queue.

## Promotions

`develop` → `staging` auto-merges with a merge commit once the repo's suite is green, unless it changes `.github/` or has `needs-human`.

The promotion into `main` (`staging` → `main`, or `develop` → `main` in a repo with no `staging`) is a production deploy, so Karel merges it by hand, with a merge commit, never a squash. Never enable auto-merge on it, and never write a workflow that does. A promote workflow labels it `needs-human` and runs `gh pr merge "$n" --disable-auto || true`, which also turns off auto-merge someone set by hand. devkit's Promotion hold workflow does the same on every event. Only a repo whose `.devkit.yml` sets `gate.main_auto_merge: true` leaves it out, and only Karel sets that.
