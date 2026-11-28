# Postgres

For Postgres, including Supabase and Neon. Confirm the major version and extensions from the repo or from Karel before you start: `supabase/config.toml`, Docker images, `.tool-versions`, or the provider's settings.

## Where it runs

- Docker Postgres at production's major version, with the same extensions. On Supabase, `supabase start` gives you the real auth schema, roles, and policies.
- A Neon or Supabase branch only when Karel names it.
- The allowlist holds `localhost`, `127.0.0.1`, and the Docker service name. The suite reads `LOADTEST_DATABASE_URL`, never `DATABASE_URL`.
- Apply the repo's real migrations to an empty database.

## Seeding

- Generate in the database with `insert ... select ... from generate_series(...)`, or stream with `COPY`. Pick each child's parent by joining against a numbered parent list.
- `select setseed(0.42)` at the start makes `random()` deterministic.
- Keep constraints, triggers, and row-level security on.
- Run `VACUUM ANALYZE` after seeding, so the planner has statistics.
- Keep each scale as a template database (`create database lt_100 template lt_100_seed`) or a `pg_dump -Fc` file.
- Size: `select pg_size_pretty(pg_database_size(current_database()))`.
- Match settings that change plans, such as `work_mem`, when you know production's.

## Measuring

- Run as the app's role. On Supabase, set `request.jwt.claims` so row-level security runs as a real user. A run as the superuser skips the policies.
- Set `statement_timeout`.
- Writes run inside a transaction that rolls back. If the path commits on purpose, reset from the template between rounds.
- For a schema fix, keep two databases from the same template: one at the base migration and one with the fix.
- The second metric is shared buffers hit plus read, from `EXPLAIN (ANALYZE, BUFFERS)`, when you want one.

## Evidence

Save `EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)` for the exact SQL the app sent, with the same role and parameters. Capture that SQL with the ORM's query log, `pg_stat_statements`, or `log_min_duration_statement = 0` on the test database. Look for:

- `Seq Scan` on a big table where a few rows come back, and a high `Rows Removed by Filter`.
- `Sort Method: external merge`: the sort spilled to disk.
- A `Nested Loop` whose inner side runs once per outer row, with a huge `loops`.
- `shared read` buffers that grow with the scale factor on a query that should stay flat.
- A `SubPlan` or function call from a row-level security policy, run once per row.

## Fixes

- Foreign keys are not indexed by default. Index the ones the hot queries filter or join on, and the ones cascading deletes walk.
- Composite indexes in filter-then-sort order, such as `(user_id, created_at desc)`.
- In row-level security policies, wrap `auth.uid()` as `(select auth.uid())` so it runs once, and index the column the policy filters on.
- Keyset pagination instead of `OFFSET`.
- `for update skip locked` for queue tables.
- Create indexes on big existing tables `concurrently` when the migration tool allows it.
- Hot filters on a jsonb key: promote the key to a column. See `tune-up` jsonb-columns.
