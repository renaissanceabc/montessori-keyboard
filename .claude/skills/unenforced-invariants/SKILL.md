---
name: unenforced-invariants
description: "Find every invariant an app relies on but does not enforce: uniqueness, references, required fields, cardinality, totals, run-once jobs, trusted inputs, ordering, and time. Report each with proof and a ranked risk, then, only when asked, move the rule down to a constraint, type, or boundary parse. Use for /unenforced-invariants, 'find invariants we rely on but don't enforce', or an audit of assumptions the data model does not hold."
disable-model-invocation: true
argument-hint: "[optional area, table, or flow to focus on]"
---

# Unenforced invariants

An invariant is something the app needs to be true every time, like "one account per email", "an order's total equals the sum of its lines", or "this webhook is handled once". An invariant is unenforced when the code relies on it and nothing makes it hold. It might be an `if` check in one writer, a comment, or a convention everyone just knows. A second writer, a retry, a backfill, or a race breaks it without warning, and the bug shows up far from where it started.

The goal is a report a person can act on. For each invariant: what the code assumes, where it relies on it, how it breaks, what happens then, and the lowest layer that could hold it. Fixes come after, and only when asked.

When an argument names an area, start there, but still follow every writer of the data it touches.

## Start

Open a todolist with one entry per phase.

1. Map
2. Collect
3. Prove
4. Rank
5. Report
6. Fix (only when asked)

## Hand-offs

Some invariants already have a skill. Note them in the report as one line pointing at that skill, and do not trace them here.

| Invariant | Skill |
| --- | --- |
| Lifecycle and status rules, such as "a cancelled order never ships" or a read-then-write race on a status | **implicit-state-machines** |
| Size assumptions, such as "this table stays small" or "this list fits in one page" | **load-test** |
| Who may read or write what: auth, tenant isolation, access policies | **security-audit**, when the repo has it |
| Two copies of a rule in code that must change together, with no data at stake | **untangle-codebase** |

## Phase 1: Map

List the places that hold or move data: database schema and migrations, server services and routes, background jobs, crons, queues, webhooks, each client app, external APIs, and env config. Record the commit you audit, so line references stay valid.

Read the schema first and write down what it already enforces: primary and unique keys, foreign keys, NOT NULL, check constraints, partial unique indexes, triggers, enums, and access policies. Everything the code assumes beyond that list is a candidate.

Note the invariants that are already enforced well, such as a unique index and a handler that catches its conflict. They are the patterns the fixes should copy.

## Phase 2: Collect

Run the signals in [`references/heuristics.md`](references/heuristics.md) over each layer. Each signal is a lead, not a finding. For each lead, write the invariant as one plain sentence in the product's words: "Each team has exactly one owner." "A refund never exceeds the payment."

Group leads by invariant, not by file. One invariant often spans a migration, two services, a cron, and a client.

## Phase 3: Prove

A lead becomes a finding when you can show all three:

- **Reliance.** A line that breaks, or gives a wrong answer, when the invariant is false. Examples: a `.single()`, a `[0]`, a `!`, a division, a lookup that assumes a hit, or a sum shown to a user. Quote it.
- **Gap.** Each writer that can make it false: a path that skips the check, a check-then-write with no lock or constraint, a retry with no idempotency key, a backfill, an admin tool, or a second client. Quote it, or name the missing constraint.
- **Consequence.** What a user or operator sees when it breaks. Write it as a concrete scenario: who does what, in which order, and what they then see.

When there is reliance and no gap you can find, it is not a finding. List it under "held by convention only" with the one check that holds it. When you cannot confirm a writer, say "I could not find a writer" rather than "nothing writes it".

Check existing data where you can do so read-only, against a local or seeded database, never production. A count of rows that already break the invariant is the strongest evidence there is. When you cannot query, write the query into the report so a person can run it.

## Phase 4: Rank

Rate each finding High, Medium, or Low with [`references/report-template.md`](references/report-template.md#severity). For each one, also name the lowest layer that could hold it, using the ladder in [`references/fix-patterns.md`](references/fix-patterns.md).

## Phase 5: Report

Write the report in the shape of [`references/report-template.md`](references/report-template.md). Lead with the count and the High findings in two or three sentences. Then a summary table, then one section per invariant, then the hand-offs, the conventions, the patterns worth copying, and what you did not cover.

Do not change code in this phase. An audit that edits as it goes cannot be reviewed as an audit.

Stop here and give the person the report. Do not start fixing until they say which findings to fix.

## Phase 6: Fix

Only when asked, and only the findings they name. Pick the fix from [`references/fix-patterns.md`](references/fix-patterns.md). Push the rule as low as it will go: the database first, then the type system, then a parse at the boundary, then an assertion with a test.

- Find or create the ENG ticket (the **tickets** skill). Follow **git-flow**, **verify-before-pr**, and **open-pr**.
- One pull request per invariant, or per class when one fix covers several, highest severity first. Fix every writer of that invariant, not only the first one.
- For each finding, add a test that breaks the invariant and fails before the fix.
- A constraint on existing data needs a cleanup first. Count the rows that break it, and put the backfill or cleanup in its own pull request before the constraint. Never delete or rewrite user data without the person's go-ahead on the exact rows.
- Any migration, backfill, constraint, or change to an access policy is a risky path. Add `needs-human` and leave auto-merge off. `needs-karel` and `needs: hands` still hold during the transition.
- Never run anything against production.

Follow the **principle-model-the-domain**, **principle-boundary-discipline**, **principle-type-system-discipline**, **principle-make-operations-idempotent**, and **principle-fix-root-causes** skills.

## Hand off

Give the report link, the count, and the High findings in the user's words. Say which layers you did not cover and which findings you handed to another skill. When you fixed things, list each pull request with its invariant and say which ones need a human.
