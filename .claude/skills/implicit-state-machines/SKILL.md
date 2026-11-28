---
name: implicit-state-machines
description: "Find state machines that a codebase encodes by accident, in booleans, optionals, status strings, nullable columns, optimistic UI values, and duplicated flags, then report their states, transitions, and risks, and fix the worst ones with guarded transitions. Use for /implicit-state-machines, 'find implicit state machines', or an audit of lifecycle and status bugs."
disable-model-invocation: true
---

# Implicit State Machines

An implicit state machine is a lifecycle that the code never names. Its state lives in a set of fields, and its rules live in scattered `if` checks. Each copy of a rule can drift from the others, and nothing stops two writers from moving the same row at once. Most lifecycle bugs come from one of these.

The goal is a report that a person can act on: each machine, where it lives, its states and transitions, what can go wrong, and how bad that is. Fixes come after, and only when asked.

## Start

Open a todolist with one entry per phase.

1. Map
2. Detect
3. Trace
4. Rank
5. Report
6. Fix (only when asked)

## Phase 1: Map

List the layers that hold state: database schema and migrations, server services and routes, background jobs and crons, webhooks, each client app, and realtime channels. Record the commit you audit, so line references stay valid.

Read the schema first. Enums, check constraints, nullable timestamps, and partial indexes tell you which lifecycles the data model already admits. Then find every writer of those columns.

Look for machines that are already explicit, such as a transition function with an allowed-from table. Note them. They are the pattern you point the fixes at.

## Phase 2: Detect

Run the signals in [`references/heuristics.md`](references/heuristics.md) over each layer. Each signal is a lead, not a finding. A lead becomes a finding when you can name at least two states and one transition that the code performs.

Group leads by the domain concept they describe, not by file. One machine often spans a column, a service, a cron, and two clients.

## Phase 3: Trace

For each machine, work out:

- **States.** List every combination of fields that the code can produce, including ones nobody meant. Name each in the user's words. Mark dead states (in the enum, never written) and impossible-but-representable states (allowed by the types, wrong for the domain).
- **Transitions.** For each writer, the from-state it assumes, the to-state it writes, and who triggers it: a user, a cron, a webhook, or a retry.
- **Guards.** Whether the write checks the from-state in the same statement, or reads first and writes later. A read-then-write is a race.
- **Copies of the rules.** Every place that branches on the state. When two copies disagree, quote both lines.
- **Sources of truth.** When the same fact is stored twice, which reader trusts which copy.

Verify each claim against the code. A finding with a wrong line reference costs the reader more than a missing one. When you cannot confirm a transition, say so.

## Phase 4: Rank

Rate each machine High, Medium, or Low with [`references/report-template.md`](references/report-template.md#severity). A machine is High when it causes a bug a user can see today, or loses or corrupts data. Put a concrete scenario next to each risk: who does what, in which order, and what they then see.

## Phase 5: Report

Write the report in the shape of [`references/report-template.md`](references/report-template.md). Lead with the count and the High findings in two or three sentences. Then a summary table, then one section per machine, then the explicit machines worth copying, then what you did not cover.

Do not change code in this phase. An audit that edits as it goes cannot be reviewed as an audit.

When a machine is subtle enough that the reader must see the bug as a path, run the **statechart** skill on it and include the chart.

## Phase 6: Fix

Only when the user asks. Pick the fix shape from [`references/fix-patterns.md`](references/fix-patterns.md). Default to the guarded transition: one conditional write from an allowed set, with side effects only for the caller whose write moved the row.

- One pull request per machine, highest severity first. Keep each one reviewable on its own.
- Fix the whole class. When one write path lacks a guard, the sibling paths on the same machine usually do too.
- Add a test for each race or bad transition the report named, and show it failing before the fix.
- Put schema changes (backfills, unique indexes, dropped columns) in their own pull request. Migrations need a human to merge.
- When one copy of the rules is on a client you cannot build here, open the pull request and say it needs a build on that platform.

Follow the **principle-model-the-domain**, **principle-make-operations-idempotent**, and **principle-fix-root-causes** skills.

## Hand off

Give the report link, the count, and the High findings in the user's words. Say which layers you did not cover. When you fixed things, list each pull request with its machine and say which ones need a human.
