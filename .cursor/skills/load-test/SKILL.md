---
name: load-test
description: Load-test the repo's database at 10x, 100x, and 1000x data with its real queries and relationships, fix what breaks, and prove the fix with statistics and a chart. Works with Postgres, Convex, or any other store, after checking which one the repo uses. Use when asked to load test, stress test, or scale test the database or schema, or to find which queries fail at scale.
---

# Load test

Find the queries that will fail as data grows, before real data finds them. Seed the real schema along its real relationships at 1x, 10x, 100x, and 1000x, time the app's real queries at each scale, fix the ones that break, then time them again and show the difference is real.

The result is a suite the repo keeps and reruns with one command, a before and after report, and a chart.

## Check the database first

Do not assume an engine. Not Postgres, not SQL, not one database. Before you plan anything, find out from the repo what stores the data, and write it down:

- Dependencies and clients: `package.json`, lockfiles, `requirements.txt`, `go.mod`, `Gemfile`. Look for `pg`, `postgres`, `drizzle`, `prisma`, `kysely`, `@supabase/*`, `mysql2`, `better-sqlite3`, `@libsql/*`, `mongodb`, `mongoose`, `convex`, `@planetscale/*`, `@neondatabase/*`, `redis`, `ioredis`, `@upstash/*`, `firebase`, `dynamodb`.
- Schema and config: `migrations/`, `prisma/schema.prisma`, `drizzle.config.*`, `supabase/`, `convex/schema.ts` and `convex.json`, `wrangler.*` (D1, KV, Durable Objects), `docker-compose*.yml`, `.env.example` variable names.
- Code: which client the hot paths actually call. A repo can carry a dependency it no longer uses.

Then record, for each store: the engine, its version or plan, where production runs it (self-hosted, Supabase, Neon, Convex Cloud, and so on), what data lives there, and which hot paths use it. A repo can have several, such as Postgres for records and Redis for sessions. Test each store that a hot path depends on.

Pick the reference for each engine and read it now:

| Engine | Reference |
| --- | --- |
| Postgres, including Supabase and Neon | [engines/postgres.md](references/engines/postgres.md) |
| Convex | [engines/convex.md](references/engines/convex.md) |
| Anything else | [engines/other.md](references/engines/other.md) |

When the repo's evidence conflicts (two clients, a schema for one engine and code for another), ask Karel once. If nobody answers, test what the hot paths call, and say what you assumed.

## Rules

- Never point the suite at production, or at any deployment or database you did not create for it. Use a local or throwaway instance. The engine reference says how. The suite refuses to run unless its target is on an allowlist it checks before every run.
- Match production where it changes the result: the engine version, extensions or components, access rules (row-level security, auth checks in functions), triggers, and the role or identity the app runs as.
- Real queries only. Drive the app's own code (repository functions, router procedures, loaders, Convex query and mutation functions) through its own client, so the work is what production does. When that is impractical, copy the query verbatim and record where it came from as `file:line`.
- Real relationships only. Derive the shape from the schema, migrations, or ORM models. Where the engine has no foreign keys (Convex, MongoDB, key-value stores), derive it from the id fields and from how the code reads one record to find another.
- Every number goes through `scripts/analyze.mjs` in this skill. Do not hand-compute medians or p-values.
- Before you report, vet the numbers with the `benchmark-checklist` skill.

## Steps

Read each reference when you reach its step. Do not read them all up front.

1. **Ticket.** Follow the `tickets` skill. One ticket covers the suite, the fixes, and the report.
2. **Check the database.** As above. The engine reference you picked applies to every later step.
3. **Inventory the queries.** List every query on a hot path: request handlers, server actions, loaders, API and tRPC routes, Convex functions, queue workers, and cron jobs. Include writes: inserts, updates, deletes with their cascades, and upserts. For each one note the source `file:line`, the tables or collections it touches, what scopes it (user, tenant, parent), and whether it paginates or is unbounded. Rank by traffic when you can tell. Skip migrations, scripts, and tests.
4. **Map the relationships.** Draw the graph from the roots (users, orgs, tenants) down to the leaves. Note which edges fan out, and how far.
5. **Build the seeder.** Read [seeding.md](references/seeding.md). Scale 1x, 10x, 100x, and 1000x, with both more tenants and heavier tenants.
6. **Build the runner and take the before profile.** Read [measuring.md](references/measuring.md). Record raw samples as JSON Lines, save the engine's own evidence (a query plan, documents read), and run `analyze.mjs` on the before samples.
7. **Find the breakers.** A query breaks when it errors, times out, or hits an engine limit, or its median at 1000x is over budget. It degrades when its growth exponent is 0.5 or more, or its p95 at 1000x is over budget. Use the engine's evidence to find out why.
8. **Fix.** Read [fixes.md](references/fixes.md) and the fixes section of the engine reference. Fix the cause, one commit per fix. Keep behavior the same, and run the repo's typecheck and tests.
9. **Take the after profile, the same way as before.** Same seed, same scales, same machine, same sample counts. Interleave the before and after sides as measuring.md describes.
10. **Report.** Read [report.md](references/report.md). The chart and the table go in the pull request body.

## Asking Karel

Ask once, at the start, only what you cannot find in the repo: the latency budget (default 200 ms median at 1000x for a read on a request path), production sizes if he has them, and which instance to use if the engine reference's local option is not available. If nobody answers, use the defaults, say so in the report, and keep going.

## Scope it down when it is big

1000x of a large schema can be more than a laptop holds. Estimate the size first (seeding.md says how). If it does not fit, scale the tables the hot queries touch and keep the rest at 1x, or stop at 100x for the big leaf tables. Say what you capped in the report. Do not drop the 1000x tier quietly.

## Pull request

Follow `open-pr`. Title it like `perf(db): load test at 1x-1000x and fix queries that break (ENG-xxxx)`. A fix that changes the schema (a migration, a new index, a new column, a changed access policy, a changed Convex schema or index) is a risky path: add `needs-human` and leave auto-merge off. When there is no schema change and Karel asked for the work, the usual auto-merge rules apply.
