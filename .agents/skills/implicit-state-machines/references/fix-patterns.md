# Fix patterns

Pick the smallest shape that makes the bad states unrepresentable or the bad transitions impossible. The examples are in SQL and TypeScript. Translate them to the repo's stack.

## Guarded transition (the default)

One function owns every move of the machine. It holds the allowed-from set for each target state and does the move in one conditional write.

```ts
const ALLOWED_FROM = {
  active: ["scheduled", "waiting"],
  ended: ["scheduled", "waiting", "active"],
  cancelled: ["scheduled", "waiting"],
} as const satisfies Record<Target, readonly Status[]>;

async function transition(id: string, to: Target) {
  const moved = await db
    .update(items)
    .set({ status: to, ...stampsFor(to) })
    .where(and(eq(items.id, id), inArray(items.status, ALLOWED_FROM[to])))
    .returning();

  if (moved.length === 0) return assertAlreadyIn(id, to);
  await sideEffectsFor(to, moved[0]);
  return moved[0];
}
```

- The `WHERE status IN (...)` makes the check and the write one atomic step. Two callers cannot both win.
- Only the caller whose write returned a row runs side effects, so emails and stats happen once.
- `assertAlreadyIn` returns success when the row is already in the target state, so retries are idempotent, and throws a clear error otherwise.
- Set the timestamps that belong to a state (`started_at`, `ended_at`) in the same write.
- Use it for approve and deny, accept and decline, advance and end, and any read-then-write found in the audit.

## One current row: partial unique index plus a locked advance

When at most one child may be in a state at a time (the current question, the active subscription, the default address):

```sql
create unique index one_current_per_parent
  on children (parent_id) where status = 'current';
```

Then move the pointer in one transaction that locks the parent row:

```ts
await db.transaction(async (tx) => {
  await tx.select().from(parents).where(eq(parents.id, parentId)).for("update");
  await tx.update(children).set({ status: "done" })
    .where(and(eq(children.parentId, parentId), eq(children.status, "current")));
  const next = await pickNext(tx, parentId);
  if (next) await tx.update(children).set({ status: "current" }).where(eq(children.id, next.id));
});
```

Do slow work (AI calls, network) before the transaction, not inside it. Backfill duplicates before adding the index, in a separate migration.

## One source of truth

When a fact is stored twice, delete one copy and derive it.

- Derive "belongs to a group" from `group_id IS NOT NULL` and drop the type column, or keep the column only as a generated column.
- Keep a flag in one table and read it everywhere. Have the other store mirror it from a trigger or not at all.
- Drop a pointer column that nothing reads, or make it the only source and drop the child status.

When both copies must stay, write them in one transaction and add a check constraint that ties them together.

## Fold booleans into one enum

```swift
enum HostAction { case idle, advancing, branching, ending, ended }
@State private var action: HostAction = .idle
```

Handlers start with `guard action == .idle else { return }`. Sheets become one optional `activeSheet` enum. Pagination becomes `enum Load { case idle, loading, loadingMore, loaded(hasMore: Bool) }`.

## One client copy of the server's rules

Define the server's state enum once on each client, with `canEdit`, `canDelete`, `isLive`, `isTerminal` as properties on it. Build them from the same allowed-from table the server uses. Delete every hand-written copy and compare against the generated API type, not raw strings.

## Reconcile optimistic state

- Apply the server's response. It knows the real outcome.
- Clear the optimistic value whenever fresh server data arrives (refresh, realtime event, refetch).
- Roll back on error.

## Explicit lifecycle column for multi-step flows

Replace inference from several tables with one `state` enum and a timestamp per step, such as `active`, `pending_purge`, `purged` with `purge_requested_at` and `purged_at`.

- Write the step that later jobs depend on first. A crash then leaves work a job will pick up, not a stranded row.
- Give failures a terminal state and an attempt count, so retries are visible and bounded.

## Claim flag and outbox

For work that must happen once (send an email, call a webhook):

- Claim with a conditional update (`set claimed = true where claimed = false`), do the work, release the claim on failure.
- On clients, keep a durable outbox with in-flight dedupe, expiry, and separate handling for permanent and transient failures.

## Remove dead states

Delete enum values that nothing writes, after a backfill confirms no rows hold them. Each dead value makes every switch longer and hides the real machine.
