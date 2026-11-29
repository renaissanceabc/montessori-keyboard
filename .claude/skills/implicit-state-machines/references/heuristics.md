# Detection heuristics

Each signal below points at a likely implicit state machine. Search for the shape, then read the writers. The grep patterns are starting points. Adapt them to the language and naming in the repo.

## 1. Boolean and optional clusters

Two or more booleans or optionals on one object that change together.

- `isLoading`, `isLoadingMore`, `hasLoaded`, `hasMore` on one store.
- `isAdvancing`, `isBranching`, `isEnding`, `hasEnded` on one screen.
- Many `show*` booleans on one view, when only one sheet or modal can be open at a time.
- Two booleans that track one connection, such as `hasEverConnected` and `droppedAfterConnect`.

Search: several `is[A-Z]`, `has[A-Z]`, `show[A-Z]` or `@State var .*: Bool` declarations within a few lines of each other.

Tell: N booleans admit 2^N combinations, and the domain allows far fewer. Ask which combinations are impossible, and whether any code path can produce one. A handler that checks some of the flags but not all of them is the usual bug.

Shape it should be: one enum or discriminated union.

## 2. Status strings and enums used loosely

- A status column or field compared as raw strings across many files.
- A typed enum converted back to a string (`.rawValue`, `String(status)`, `status as string`) and compared by hand.
- `switch` or `if` chains on status that repeat in many files, each with its own idea of which states allow an action (`canEdit`, `canDelete`, `isLive`).
- Enum values that nothing writes. Search each value for writes, not reads.

Search: `status ==`, `status ===`, `status IN`, `case "`, `.rawValue ==`, and the literal of each enum value.

Tell: two copies of a rule disagree, such as a client offering an action the server rejects.

## 3. Nullable columns and timestamps that encode a phase

- `started_at`, `ended_at`, `deleted_at`, `processed_at`, `enriched_at`, `expires_at` where null means one state and set means another.
- A pair of nullables that make four states, such as a code plus its expiry.
- A timestamp that means "done" on both success and failure, with the outcome hidden in a JSON field.
- A column that should follow from the status, with no constraint to say so ("ended implies ended_at is set").
- A default of `now()` on a column whose meaning is "when it happened", so rows that have not happened yet carry a time.
- A column that is written but never read, which goes stale.

Search: the schema for nullable timestamp columns, then `IS NULL` and `IS NOT NULL` in queries.

Tell: null means more than one thing, such as pending, in flight, or failed.

## 4. Duplicated sources of truth

The same fact stored in two places that can disagree.

- A type column and a foreign key that both say "belongs to a group".
- A flag in a profile table and the same flag in auth metadata.
- A pointer column (`current_x_id`) and a status on the child row (`status = 'current'`).
- A cached count next to the rows it counts.

Search: pairs of columns with related names, and any place that writes both in separate calls.

Tell: one writer updates one copy and not the other, or two clients read different copies. A dropped check constraint in the migrations is a strong sign that the two drifted once already.

Shape it should be: derive one from the other, or write both in one transaction with a constraint.

## 5. Optimistic UI state

- A local value that overrides the server's value while set, such as `optimisticStatus ?? serverStatus`.
- A local value that is set on an action and never cleared.
- A server response that would correct the guess and is discarded (`_ = try await`, an ignored promise result).
- Disabled buttons as the only guard against overlapping actions.

Search: `optimistic`, `pending`, `local` prefixes, `?? ` fallbacks to server data, and discarded awaits.

Tell: the guess can be wrong, such as "seat" when the server put the user on a waitlist, and the screen keeps showing it.

Shape it should be: apply the server's answer, and clear the local value whenever fresh server data lands.

## 6. Unguarded read-then-write transitions

- A service that reads a row, checks its status in code, then updates by id alone.
- A multi-step change (demote the old, pick the next, promote it, update a pointer) with no transaction or lock.
- An awaited network or AI call between two writes that belong together.
- Two exits from one state that behave differently, such as "leave" skipping the waitlist promotion that "cancel" does.

Search: `select` or `find` followed by `update ... where id =` without a status condition. Also handlers that `await` between two writes.

Tell: two actors (owner and admin, host and co-host, double tap, two cron runs) can both pass the check. Look for code that already copes with duplicates, such as sorting to pick one of several "current" rows.

## 7. Multi-step lifecycles spread across tables and jobs

- Deletion, erasure, onboarding, billing, sync, or import flows whose state is inferred from several tables.
- A state inferred from absence, such as "purged means the metadata is empty".
- A step that marks itself done before the step that a later job depends on, so a crash in between strands the row.
- Retry policies that differ for the same kind of failure, or a failure with no terminal state and no attempt limit.

Search: crons and background jobs, then the predicates they use to select work.

Tell: a crash or partial failure between two writes leaves a row that no job will ever pick up.

## 8. Lifecycle checks missing from actions

- An action that should only work in some states and checks none, such as cancelling after an event ended.
- A route that triggers work (generation, notification, promotion) on a parent that may already be terminal.

Search: each mutating route or service method, and ask what parent state it requires.

## What is not an implicit state machine

- A single boolean with two meaningful states and one writer.
- Derived view state computed from server data on every render.
- A machine that already has one transition function, an allowed-from table, and guarded writes. List it under patterns to copy.
