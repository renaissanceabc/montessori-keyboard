# Any other engine

For an engine with no reference here: MySQL, SQLite, D1, libSQL, MongoDB, DynamoDB, Firestore, Redis, and the rest. Build the adapter from the engine's own docs before writing the suite. Do not carry over Postgres habits. Answer each question with a source (a docs page, the installed version's CLI help, or a run), and write the answers into the suite's README.

## Questions to answer first

1. **Version and hosting.** Which version and plan does production run, and where? The repo's config, lockfile, or Karel.
2. **A safe instance.** How do you run it locally or throwaway, at that version? Docker image, emulator, local mode, or a branch. An emulator can differ from the real service in limits and speed. Say so if you use one.
3. **Schema.** Where does the repo define it, and how is it applied? Migrations, a schema file, or nothing (schemaless). For schemaless stores, derive the shape from the code that writes and reads.
4. **Relationships.** Foreign keys, references, embedded documents, or key naming conventions. How does the code get from a parent to its children?
5. **Bulk load.** What is the fastest supported load path? Bulk insert, import tool, batch write API, pipeline.
6. **Reset.** How do you snapshot and restore it in seconds?
7. **Evidence.** What does the engine say about a query's work? `EXPLAIN` and `EXPLAIN ANALYZE` (MySQL), `EXPLAIN QUERY PLAN` (SQLite, D1, libSQL), `explain("executionStats")` (MongoDB), consumed capacity (DynamoDB), `SLOWLOG` and `--bigkeys` (Redis). Use its work count as the second metric where it has one.
8. **Limits.** What fails rather than slows? Per-request read or write caps, item or document size caps, execution time caps, rate limits, hot partitions or hot keys. These are the breakers to look for.
9. **Concurrency.** How does it handle conflicting writes? Locks, optimistic retries, last write wins. Run a concurrency variant when hot paths write.
10. **Access rules.** Where are permissions enforced? In the database, in rules files, or in app code. The runner must go through them.

If a question has no answer you can verify, say so in the README and in the report, and keep that part out of the verdict.

## Then

Follow seeding.md, measuring.md, and fixes.md with your answers in place of the engine specifics. Record samples in the same JSON Lines format, so `analyze.mjs` and the chart work unchanged. When the adapter is solid, propose it as a new file under `references/engines/` in devkit, so the next repo on that engine starts from it.
