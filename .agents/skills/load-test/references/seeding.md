# Seeding

Build data that has the shape of production at 1x, then multiply it. The point is to make the engine face what it will face at scale, so the shape matters more than the values.

The engine reference says where the instance runs and how to load data fast. This file covers what to load.

## The target

- Load into a local or throwaway instance only. The engine reference names the options.
- The suite reads its target from its own variable, such as `LOADTEST_DATABASE_URL` or `LOADTEST_CONVEX_URL`, never from the app's usual one. It exits unless the target is on an allowlist in the suite, checked before every seed and every run.
- Build the schema the way the repo does: its migrations, its schema push, or its deploy of schema and functions. Do not hand-write it.

## The 1x base

1x is a realistic small production. Get it from, in order:

1. Sizes Karel gives you from production.
2. Fixtures, seed files, or analytics in the repo that state sizes.
3. The product: how many items a typical user makes in a month, how many members a typical org has. Write the assumptions down in the suite's README.

For each table or collection, decide its parent, its children per parent (the fan-out), and how that fan-out is spread.

## Scaling

Two axes, and both matter:

- **Volume.** Multiply the number of roots (users, orgs, tenants) by the scale factor and keep each tenant's own shape. Total rows grow by the factor. This exposes queries that scan across tenants, global feeds, admin lists, counts, and anything without a selective index.
- **Heavy tenant.** Give one tenant (a "whale") fan-out multiplied by the scale factor at every level it owns. This exposes queries scoped to one user that look fine on average, such as listing a user's items without a limit, or an N+1 over a user's children.

Measure each scoped query twice per scale: as a median tenant and as the whale. Tag the samples with `variant: "median"` and `variant: "whale"`.

Keep 1x in the run. It is the baseline the growth exponent is measured from.

## Realistic values

- Skewed fan-out, not uniform. Use a Zipf or log-normal spread, so a few parents have many children. Uniform data hides the hot spots.
- Real value sizes: text lengths, nested objects and JSON payloads, and arrays like the real ones. Record and document size changes what the engine reads.
- The real mix of statuses, booleans, and nulls or missing fields, and the share of soft-deleted rows. A filter behaves differently at 5% than at 50%.
- Timestamps spread over a realistic history, so range filters and ordering by time select what they would in production.
- Constraints, triggers, access rules, and validators stay on. They are part of the cost.

## Rules for any engine

- Load in bulk with the engine's fastest path, not one record at a time through the app. At 1000x, one at a time takes hours.
- Seed parents before children, and pick each child's parent by its fan-out distribution.
- Make it deterministic with a fixed seed. The before and after runs must see the same data.
- Let the engine catch up after loading: statistics, index builds, compaction, whatever it has. The engine reference says what.
- Keep each scale as a snapshot you can restore in seconds, so a rerun or a write test can reset.

## Size check

Before seeding 1000x, seed 10x, then read the instance's size and the time the load took. Multiply by 100 for 1000x, and compare with free disk, memory, and time. If it does not fit, see "Scope it down" in SKILL.md.
