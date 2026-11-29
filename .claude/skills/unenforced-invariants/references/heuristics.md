# Detection heuristics

Each signal below points at an invariant the code likely relies on. Search for the shape, then read the writers. The grep patterns are starting points. Adapt them to the language and naming in the repo.

## 1. Uniqueness

The code assumes one row per key, and the schema allows many.

- A lookup that returns one row (`.single()`, `.first()`, `findFirst`, `LIMIT 1`, `[0]`, `rows[0]`) on columns with no unique index.
- A "check then insert": select by email or slug, insert when there is no hit. Two requests at once both insert.
- A "one per parent" rule, such as one primary address or one owner per team, with no partial unique index.
- A case or whitespace rule: emails compared lowercase in code but stored as typed.

Search: `.single(`, `findFirst`, `findUnique` on non-unique fields, `LIMIT 1`, `\[0\]`, `exists` followed by `insert`.

## 2. References

The code assumes a related row exists.

- A `_id` column with no foreign key.
- A join or lookup followed by `!`, `as X`, or no null check.
- A delete of a parent that leaves children, or a soft delete that live queries still join through.
- An ID that points into another system (Stripe, auth provider, storage key) and is never checked.

Search: columns ending `_id` without `references`, `!` after a lookup, `deleted_at` with joins that do not filter it.

## 3. Required fields and shapes

The code assumes a value is present or well formed.

- A nullable column read with `!`, a default, or no check, on a path where null would be a bug.
- A jsonb or JSON column cast to a type and never parsed.
- A string column holding a fixed set of values, compared as literals, with no enum or check constraint.
- Numbers that must be positive, in a range, or whole (quantities, money in cents, percentages) with no check.

Search: `as ` casts on JSON, `JSON.parse(` without a schema, `!` on column reads, numeric columns without `CHECK`.

## 4. Cardinality and relationships between rows

- "Exactly one", "at least one", or "at most N" per parent: one active subscription, at least one admin, at most three seats.
- A removal that can take away the last required child, such as the last admin leaving.
- Ranges that must not overlap, such as bookings or price periods.
- Orders that must stay a sequence: positions, versions, or counters with no gaps or duplicates.

Search: `count(` compared to a constant, `.length === 1`, `position`, `sort_order`, `version`, date range columns.

## 5. Derived values

The same fact stored twice, and the code assumes both agree.

- A total next to its line items, a cached count next to the rows it counts, a balance next to the ledger.
- A denormalized name or email copied onto another row.
- A value computed on the client and trusted by the server.

Search: columns named `total`, `count`, `balance`, `_cached`, and every writer that changes one side without the other.

## 6. Run once, and in order

- A webhook or queue handler with no idempotency key or dedupe table.
- A cron that assumes one instance runs at a time, with no lock.
- A retry that repeats a side effect: an email, a charge, an insert.
- Handlers that assume events arrive in order, such as `updated` after `created`.
- A migration or backfill that assumes it runs once.

Search: webhook routes, `retry`, `attempts`, cron schedules, `ON CONFLICT` (or its absence) on inserts from handlers.

## 7. Trusted inputs

Data from outside the process used as if it were already checked.

- Request bodies, query strings, and route params used without parsing.
- External API responses cast to a type.
- Env vars read with `!` or `process.env.X as string`, with no check at startup.
- Messages from another service, a queue, or local storage, used without a version or shape check.

Search: `req.body`, `searchParams.get(`, `process.env.`, `await res.json()` followed by a cast, `localStorage.getItem(`.

## 8. Time and ordering

- Timestamps compared across machines or time zones, or dates stored without a zone.
- "Start before end" with no check.
- An expiry checked in one reader and not another.
- `now()` taken at two different times in one operation.
- Sorting on a column that is not unique, so the order changes between pages.

Search: `new Date(`, `Date.now()`, `timestamp without time zone`, `ORDER BY` on non-unique columns with `OFFSET`.

## 9. Comments and names that state a rule

A comment or name that states a rule is the cheapest lead there is.

Search: `must`, `always`, `never`, `assume`, `should not happen`, `can't be`, `invariant`, `TODO: enforce`, `unreachable`, and functions named `assert*`, `ensure*`, `validate*` that only some writers call.
