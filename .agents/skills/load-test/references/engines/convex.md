# Convex

For a repo whose data lives in Convex: a `convex/` directory with `schema.ts`, the `convex` package, and `CONVEX_DEPLOYMENT` or `CONVEX_URL` in the env.

Convex changes fast. Before you rely on a limit, a CLI flag, or a log field below, check it against the installed `convex` version (`npx convex --version`) and the current docs at docs.convex.dev, especially the limits page. Write the version and the limits you found into the suite's README.

## What is different

- No SQL, no planner, no `EXPLAIN`. A query reads exactly what its code tells it to: an index range with `.withIndex(...)`, or the whole table when it starts from `ctx.db.query("t")` with only `.filter(...)`. `.filter()` does not use an index. It reads every document in the range and drops the ones that fail.
- No foreign keys. Relationships are `v.id("table")` fields, and the code follows them with `ctx.db.get(id)` or an index on the id field. Map the graph from those fields and from the code that reads them.
- Hard limits per function call: documents scanned, bytes read, documents and bytes written, and execution time. A query that crosses one throws. That is the main way a Convex query breaks at scale. It does not get slow first, it fails.
- Mutations are transactions with optimistic concurrency. Two mutations that touch the same documents conflict, Convex retries, and enough conflicts fail the mutation.
- Queries are reactive. A subscribed query reruns whenever a document in its read set changes, so a big read set costs on every write, not only on load.

## Where it runs

- A local deployment: `npx convex dev --local`, or the open source backend in Docker. Both give a backend on `127.0.0.1` that runs the repo's real schema and functions.
- A separate dev deployment only when Karel names it.
- Never a production deployment. Never run `npx convex deploy` or `--prod` from the suite. The allowlist holds `127.0.0.1` and `localhost` URLs, and the suite exits when `CONVEX_DEPLOYMENT` starts with `prod:` or the URL is not allowlisted.
- Push the repo's real `convex/` code to the local deployment. Auth providers, components (aggregate, sharded counter, rate limiter, and so on), and environment variables must be set there the way production has them, or the functions behave differently.

## Seeding

- Seed through internal mutations that insert a batch of documents each. Keep each batch well under the per-call write limit, and drive the batches from a script with `npx convex run` or from an internal action that loops. Insert parents first and keep their ids, so children reference real ids.
- For big leaf tables, `npx convex import --table <name> file.jsonl` is faster. Write the parent id strings you kept into each document's reference fields.
- Put seed functions in a file that production cannot call: internal functions only, guarded by an env flag that only the local deployment sets. Say in the pull request body how they are kept out of production.
- Use a seeded generator in the script for determinism.
- Wait until indexes have finished building before you measure. Check the dashboard or the CLI.
- Snapshot each scale with `npx convex export --path lt_100.zip`, and restore it with `npx convex import --replace` before a run that writes.
- Size: the export's size and the dashboard's table sizes.

## Measuring

- Call the app's real public functions with `ConvexHttpClient`: `client.query(api.items.list, args)` and `client.mutation(...)`. Time the client side.
- Run as a real user. Give the local deployment a test auth provider that the runner can mint tokens for, and call `client.setAuth(token)`. If that is not possible, call an internal wrapper that runs the same handler with a fixed user, and say so in the report.
- A thrown limit error is a sample with `ok: false`. Record the error message in a side file, since it names the limit.
- Record documents read and bytes read for each call where the deployment reports them: function execution records in the log stream or `npx convex logs`, or the dashboard's insights. Check which fields your version gives. Use `--metric docsRead` in `analyze.mjs`. Documents read growing with the scale factor is the clearest Convex signal, often long before the time crosses the budget.
- Mutation conflicts: run writes with a concurrency variant, such as `c16`, and count the failures and retries.
- Reactivity, optional: hold N subscriptions with `ConvexClient` on the hot queries while a writer runs, and measure the rerun rate and the time to update.
- For a schema or index fix, keep two local deployments from the same snapshot, one per side, and alternate between them in each round.

## Evidence

For each breaker, save the function's code path and its read pattern: which index it uses, whether it uses `.filter()`, `.collect()` or `.take()`, how many `ctx.db.get` calls it makes per result, and the documents read at each scale.

## Fixes

- `.filter()` on a hot query: add an index in `schema.ts` and use `.withIndex(...)`. Fields matched with `eq` come first in the index, then the range or sort field.
- `.collect()` on a set that grows: `.paginate(paginationOpts)` or `.take(n)`, and make the client page.
- A count or sum over a big set: keep it in a counter document that the writes maintain, or use the aggregate component.
- Write conflicts on one hot document (a counter, a "last seen" field on a user): move it to its own small document, or use the sharded counter component.
- A big document read for one field: move the large or often-changing field to its own table, so reads and reactive reruns stay small.
- N+1 `ctx.db.get` calls: each one counts toward the limits. Denormalize the field the list shows, or read the children with one index range.
- A schema or index change runs a backfill on deploy. On big tables, check the docs for staged index builds. It is a risky path: add `needs-human`.
