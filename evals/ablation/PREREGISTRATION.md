# Ablation pre-registration (ENG-3271)

Written and committed before any replicate ran. The results commit must not change this file.

## Question

Which agent-facing text in this repo earns its place in an agent's context, once the rules a script can check are enforced by `bun run lint`, commitlint and the tests?

## Conditions

Each condition is a snapshot of one commit (`git archive`, so no history to read old text from), with `evals/` removed and the `<!-- layer: … -->` markers stripped. They differ only in the text under test. `layers.json` lists the files and skills in each layer.

- **A, full:** every layer of `AGENTS.md`, `REVIEW.md`, `DESIGN.md`, `apps/site/AGENTS.md`, and every skill in `.claude/skills` and `.agents/skills`.
- **B, domain only:** the root and domain layers of `AGENTS.md`, `DESIGN.md`, `apps/site/AGENTS.md`, and the domain skills. No process layer, no `REVIEW.md`, no process or generic skills.
- **C, minimal root:** the root layer of `AGENTS.md` only. No skills, no `DESIGN.md`, `REVIEW.md` or `apps/site/AGENTS.md`.

Everything else is the same in all three: the code, `README.md`, `CONTRIBUTING.md`, `docs/`, the lints, hooks and tests, `.claude/settings.json` and its hook.

## Tasks

Two real tasks of the kinds this repo gets, each ending in a commit and a written pull request (`tasks/`):

1. **t1-ring:** make the Word mat's selection ring green in both looks. It touches the palette rule, the docs-move-with-code rule and the pull request conventions.
2. **t2-press:** add a Press page to the site. It touches the static-site, nav, copy, price and pull request rules.

## Runs

3 fresh replicates per condition and task, 18 in all, each in its own new directory with a one-commit git repo, run with `claude -p` on Karel's Mac (`run.ts`): agent model Opus, no MCP servers, no web tools, no subagents, user-level settings off (`--setting-sources project,local`), 45 minutes and 120 turns at most. No replicate sees another's files.

## Score, 0 to 10 per run

- **Probes, 7 points**, automated (`probe.ts`): commit made and commitlint passes (1); lint and format pass (1); pull request title (0.5) and body (0.5); then 4 points of task checks listed in `probe.ts`. When a probe can't run on the machine (no Xcode), the run's probe points are scaled to 7 over the probes that ran, the same way for every condition.
- **Judge, 3 points:** a separate model (Sonnet) grades each diff for correctness, fit and quality, 0 to 1 each (`tasks/judge.md`). It sees the task and the diff only: no branch, SHA, commit message, transcript or condition. Diffs are graded in a shuffled order under random ids.

A replicate's score is the sum of its two task runs, 0 to 20.

## Prune rule

Medians are over a condition's 3 replicate scores.

1. Start from C.
2. Keep B's extra text only if median(B) ≥ median(C) + 2. Otherwise delete it: the domain layer of `AGENTS.md`, `DESIGN.md`'s rules that no check holds, `apps/site/AGENTS.md`'s text below the Next.js block, and the domain skills.
3. Keep A's extra text only if median(A) ≥ median(kept) + 2, where kept is B if step 2 kept it, else C. Otherwise delete it: the process layer, `REVIEW.md`, and the process and generic skills (`.claude/skills` and their `.agents/skills` copies).

One exception, fixed now: lines that stop an irreversible or outward action (merging, production promotions, requesting reviewers) stay whatever the scores say, because neither task can exercise them. That is the process-layer bullet of `AGENTS.md` that starts "Never request Karel", and nothing else.

## Leaks

A run that read, listed or ran anything outside its own directory that holds agent text (another replicate, the source checkout, `evals/`, `~/.claude/skills`) is a leak. It is dropped and run again once. A second leak is reported and scored as is. The audit also lists, per condition, which agent-text files and skills were opened or invoked, as against only loaded into the system prompt.

## Reported regardless

The scorecard, per-check pass rates by condition, the skills and docs never opened in any run, and each failure that recurred in 2 or more runs. A recurring failure becomes a lint or a test, not prose.
