# Fixes

Fix the cause the engine's evidence shows, the smallest change that makes the query flat. Measure each one. Do not stack five changes and credit them together.

The engine reference lists the fixes that are specific to it. These apply to every engine:

| Symptom | Fix |
| --- | --- |
| A filter or lookup reads the whole table or collection | An index that matches the filter, and a query that uses it. |
| Filter plus sort reads everything, then sorts | A compound index in filter-then-sort order, such as `(user_id, created_at)`. |
| Deep pages slow down linearly | Cursor (keyset) pagination on an indexed, unique sort key. |
| A user's list grows without bound | A limit and pagination in the API, not only in the UI. |
| One query per child record in app code (N+1) | One batched read, a join, or the client's batched include. |
| A count over a big set on every request | Count only what the page shows, cache it, or keep a counter that writes maintain. |
| Access rules evaluated once per record with a lookup | Resolve the identity once, then filter on an indexed column or field. |
| Whole records or large nested payloads loaded for a few fields | Read only what you use, or move the hot field out of the payload. See `tune-up` (columns, jsonb). |
| A delete fans out through big child sets | Index the child's parent reference. For very large trees, delete in batches in a job. |
| Lock waits or write conflicts under concurrency | Shorter transactions, no shared hot record, a sharded counter, or a queue that skips locked work. |

Indexes cost writes and storage. Add the ones a measured query needs, and check that the write paths on that table did not regress at 1000x.

## Shipping a fix

- A schema change goes through the repo's normal path: a migration, a schema push, or a schema file deploy. Say in the pull request body how long the index build or backfill took at 1000x, and whether it blocks writes.
- A schema change is a risky path. Add `needs-human` and leave auto-merge off.
- A query-only fix still runs the repo's typecheck and tests, and must return the same results. Check that with a test, or by comparing results before and after on the seeded data.
- If a fix is large or needs product input (an API now paginates, a screen shows a count differently), do not build it in this pull request. Write it up as its own ticket with the numbers, and leave that query marked unfixed in the report.
