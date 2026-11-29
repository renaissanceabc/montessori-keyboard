# Report template

Write the report as a document the user can share. Keep the words plain and use the product's names for things.

## Shape

```markdown
# <App> unenforced invariants

Audit of <owner/repo> at <branch> commit <sha>. Analysis only, no code changed.

## Summary

<Count> unenforced invariants. <The High ones, in one sentence each, as the user sees the bug.>
<Where most of the risk sits, and what the schema already holds well.>

| # | Invariant | Where it is relied on | Severity | Lowest layer that can hold it |
|---|-----------|-----------------------|----------|-------------------------------|
| 1 | <One plain sentence> | <file or flow> | High | Unique index |

## <Area>

### <Invariant, as one plain sentence>

Relied on: <file:line, quoted>. <What breaks or goes wrong when it is false.>

Gaps:
- <Writer or missing constraint>. <file:line>.

Scenario: <who does what, in which order, and what they then see.>

Existing data: <count of rows that already break it, or the read-only query to find out.>

Suggested fix: <one or two sentences, pointing at a pattern from fix-patterns.md, and whether it needs a cleanup first.>

## Handed to other skills

- <Invariant>: <skill>, because <one line>.

## Held by convention only

- <Invariant>: held by <the one check>, <file:line>. Fine today; breaks when a second writer appears.

## Already enforced: patterns worth copying

- <Name> (<file:line>): <why it is a good template>.

Not covered: <layers, apps, or packages you did not read, and data you could not query>.
```

## Severity

- **High.** Rows already break it, or a single ordinary action breaks it: data loss or corruption, money or access granted wrongly, a crash on a hot path, or a user who sees someone else's data.
- **Medium.** It breaks only under a race, a retry, a double tap, or a second writer that exists today but runs rarely, such as an admin tool or a backfill.
- **Low.** Latent: held by convention, and nothing breaks it yet.

Raise a level when it touches auth, billing, deletion, or anything a user cannot undo.

## Rules for each finding

- Give a file and line for each claim, at the audited commit.
- Write the invariant in the user's words, not as a column name.
- Prove reliance, gap, and consequence. Without all three, it is not a finding.
- Say "I could not find a writer" rather than "nothing writes it" when you searched but are not certain.
- Keep fixes as suggestions. The audit does not change code.
