# Fix patterns

Push each rule as low as it will go. A lower layer holds for every writer, including ones that do not exist yet. Go up a rung only when the lower one cannot express the rule.

## The ladder

1. **Database.** The rule holds for every writer, every script, and every backfill.
2. **Type.** The rule holds for every caller that compiles.
3. **Boundary parse.** The rule holds for everything that enters through one door.
4. **Assertion and test.** The rule is checked, not held. Use this only when nothing lower can express it, and fail loudly.

A rule that is enforced in the database still needs the code to handle the rejection. A unique violation should become a clear error or an upsert, not a 500.

## Database

| Invariant | Pattern |
| --- | --- |
| One per key | Unique index. For a case rule, a unique index on `lower(email)` or a `citext` column. |
| One per parent, among some rows | Partial unique index: `UNIQUE (team_id) WHERE role = 'owner'`. |
| Row exists | Foreign key with an explicit `ON DELETE` (restrict, cascade, or set null, chosen on purpose). |
| Present | `NOT NULL`, after a backfill. |
| Fixed set of values | Enum type or `CHECK (status IN (...))`. |
| Range or sign | `CHECK (quantity > 0)`, `CHECK (starts_at < ends_at)`. |
| No overlap | Exclusion constraint on a range (`EXCLUDE USING gist`). |
| At least one, or a total that must match | A trigger, or compute it in a view instead of storing it. Prefer deriving over storing. |
| Run once | Unique key on the idempotency key or event id, and `INSERT ... ON CONFLICT DO NOTHING` before the side effect. |
| One cron at a time | Advisory lock or a lease row with an expiry. |

For Convex, Firestore, and other stores without constraints, enforce it in the single mutation that writes the table, check it inside the same transaction, and make that mutation the only writer.

### Adding a constraint to existing data

1. Count the rows that break it, with a read-only query.
2. When the count is above zero, decide with the person what each bad row should become. Put that cleanup in its own pull request.
3. Add the constraint so it does not lock the table for long. In Postgres, add it as `NOT VALID`, then `VALIDATE CONSTRAINT`, and build indexes `CONCURRENTLY`.
4. Make the app handle the new rejection before or with the constraint.

Every step here needs `needs-human`.

## Type

- Replace optional fields that go together with a discriminated union, so a half-set object cannot be built.
- Use branded types for IDs and for values that passed a check (`Email`, `PositiveCents`), so unchecked values do not compile where checked ones are needed.
- Replace `!` and `as` with a type that holds the guarantee, or with a parse.

## Boundary parse

- Parse each input once at the edge with a schema (zod, valibot, or what the repo uses) and pass the parsed value inward. Do not re-check deeper in.
- Parse external API responses and queue messages the same way. A failed parse is an error you log, not a cast.
- Check required env vars at startup through the repo's env layer, so a missing one fails the boot and not the first request.

## Assertion and test

- Assert where the rule is relied on, with a message that names the invariant.
- Add a test that tries to break it: two writers at once, a retry, the last admin leaving. It should fail before the fix.
- Prefer a property test when the rule is about all inputs, such as "total equals the sum of lines".
