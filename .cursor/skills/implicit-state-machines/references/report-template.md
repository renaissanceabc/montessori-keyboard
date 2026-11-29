# Report template

Write the report as a document the user can share. Keep the words plain and use the product's names for things.

## Shape

```markdown
# <App> implicit state machines

Audit of <owner/repo> at <branch> commit <sha>. Analysis only, no code changed.

## Summary

<Count> implicit state machines. <The High ones, in one sentence each, as the user sees the bug.>
<Where most of the risk sits, and which machine is already explicit.>

| # | State machine | Where | Severity | Top risk |
|---|---------------|-------|----------|----------|
| 1 | <Name (the fields involved)> | <layer or file> | High | <one line> |

## <Area>

### <Machine name>

<One paragraph: what the machine is, and which fields hold it.>

States:
| State | How it is recognised |
|-------|----------------------|

Transitions: <from> to <to> (<trigger>), ... Or a from/to table when there are more than five.

Risks:
- <Risk>. <File:line>. <Concrete scenario: who does what, in which order, what they see.>

Suggested shape: <one or two sentences, pointing at a pattern from fix-patterns.md>.

## Already explicit: patterns worth copying

- <Name> (<file:line>): <why it is a good template>.

Not covered: <layers, apps, or packages you did not read>.
```

## Severity

- **High.** A bug a user can see today, data loss or corruption, money or access granted wrongly, or a row stranded where no job will reach it.
- **Medium.** A race that needs two actors or a double tap, client and server rules that disagree, two sources of truth that clients read differently, or an action that ignores a terminal state.
- **Low.** Latent: nothing triggers it yet, a dead enum value, a stale column nobody reads, or a cluster of booleans that works but should be one enum.

Raise a level when the machine touches auth, billing, deletion, or anything a user cannot undo.

## Rules for each finding

- Give a file and line for each claim, at the audited commit.
- Name states in the user's words. Put the field values in the "How it is recognised" column.
- Quote both sides when two copies of a rule disagree.
- Say "I could not find a writer" rather than "nothing writes it" when you searched but are not certain.
- Keep fixes as suggestions. The audit does not change code.
