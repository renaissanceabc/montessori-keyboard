---
name: untangle-codebase
description: "Untangle a whole codebase so agents working in it read less per change, break less without noticing, and debug faster. Lists every hidden link, needless link, surplus piece, and special case, redesigns from first principles, stops for a go-ahead on the plan, then lands the fixes as a series of needs-human pull requests until nothing worth fixing is left. Use for /untangle-codebase, 'untangle this codebase', or a whole-repo structural refactor."
disable-model-invocation: true
argument-hint: "[optional area or concern to focus on]"
---

# Untangle codebase

Start a thorough refactor of this codebase and complete it to the end. Treat it as a goal, not a task: once the plan has a go-ahead, keep going across pull requests and sessions until the done list at the bottom holds.

**Why do this at all?**

- **Better output:** agents write better code in a well-structured codebase.
- **Cheaper and faster changes:** agents spend fewer tokens searching and more on the problem.
- **Fewer silent breaks:** agents break less without noticing.
- **Faster debugging:** agents find root causes faster.

When an argument names an area or concern, start there, but still follow every link out of it.

## Start

Open a todolist with one entry per step.

1. Ask
2. List every problem
3. Redesign
4. Checkpoint
5. Fix everything on the list
6. Check, and repeat until done

Find or create the ENG ticket for the untangle (the **tickets** skill). One ticket covers the whole untangle. Every pull request says `Part of ENG-xxxx`, and the last one says `Fixes ENG-xxxx`.

Keep the decision log from the start. Its format and where it lives are in [`references/decision-log.md`](references/decision-log.md). Sessions end and context compacts; the log is what lets the next one carry on.

## 1. Ask

Besides untangling the codebase, there are two other things you may do:

| Addition | What it does |
| --- | --- |
| **Comments** | Remove comments that only restate the code. |
| **Tests** | Remove tests that wouldn't catch a real bug, and fix the ones that fail without one. |

List these, with their exact descriptions, for the user and ask which ones to do. Then do only those. Record the answer at the top of the decision log.

When nobody is there to answer (an unattended run), do neither and say so in the log.

## 2. List every problem

Don't change anything yet.

Go through the codebase asking one thing: **should these pieces change together?** Write down every place the code gets the answer wrong, as in the [decision log example](references/decision-log.md#example). There are only three ways to get it wrong.

**Hidden links:** pieces that must change together, where the code doesn't show it.

- Copies of logic or values: change one and the others must change too, but nothing says so.
- A module that reads a global or file set by another module: change that module and this one breaks, but nothing shows it (self-contained code).
- A feature split across folders by layer, or related code in different folders: one change needs all of them, but the layout hides that (domain-driven code, colocation).
- A call order or convention callers just have to know: change it and callers break, but nothing warns them (explicit over implicit).

**Needless links:** pieces tied together that change for different reasons.

- Callers that depend on internals: the internals change for their own reasons, and the callers break anyway (encapsulation).
- Stable code that imports something more volatile: the stable code has to change whenever the volatile code does (dependency direction).
- A general function with a parameter only one workflow understands: the function has to change whenever that workflow does (caller vocabulary).
- A shallow module: its interface changes whenever its internals do, so its callers change with it (deep modules).

**Surplus:** pieces with no reason of their own to change.

- Wrappers: they only change when the thing they wrap does (pass-through wrappers).
- Extension points and config for things that never vary: nothing will ever change them (speculative generality).
- Dead code: nothing uses it, so nothing will ever need it to change.

Also write down every **special case**: code that exists for one situation instead of following from how the system works. Each one is a requirement the design never accounted for, so use them to work out what the system needs to be.

- An `if` for one value
- A parameter for a specific caller
- A swallowed exception
- A retry or sleep
- A disabled or skipped test

A cluster of special cases around one status field, boolean, or nullable column is usually an implicit lifecycle. Note it, and run the **implicit-state-machines** skill on it rather than untangling it by hand.

Use the repo as evidence, not only the code. Run [`scripts/cochange.mjs`](scripts/cochange.mjs) for how often each file changes and which files change together; a pair that always changes together across folders is a hidden link. Script an import graph for the repo's language, and keep it to rerun as you go.

## 3. Redesign from first principles

Work out the fixes as if the system had known today's requirements from the start. Look for the one fix behind several problems, which often looks nothing like them. Don't fix special cases one by one.

Ask the same thing of every fix, even one that looks better in the code: pieces that change together end up together, pieces that don't aren't tied, and everything depends on what changes less.

Write each fix above the problems it solves, as in the [decision log example](references/decision-log.md#example). Then order the fixes: a fix that others build on goes first, and a fix that touches a schema, a public API other repos call, or a client you cannot build here gets its own pull request.

Copy the ordered fix list into the ticket before you change code, so the plan can be read without the session.

Follow the **principle-redesign-from-first-principles**, **principle-fix-root-causes**, and **principle-subtract-before-you-add** skills.

## 4. Checkpoint

Stop here. Post the ordered fix list to the user with the ticket link, and wait for a go-ahead before changing any code. The user may drop, reorder, or merge fixes; update the log and the ticket to match. An unattended run ends at this step, with the plan in the ticket.

After the go-ahead, step 6 may add fixes to the log. Batch them and check in again before landing a new fix that changes a public interface, a schema, or more than one package.

## 5. Fix everything on the list

Before the first change, run the repo's checks and record what passes. That is the behavior you must keep. Where an area you will move has no test that would catch a regression, add a behavior test first, in its own commit (**principle-test-behavior-not-implementation**).

Land one pull request per fix, in the order from step 3. Each one is small enough to review on its own, follows the **git-flow**, **verify-before-pr**, and **open-pr** skills, and carries the `needs-human` label so it never auto-merges. A structural refactor is easy to approve on the diff and hard to judge without the plan, so each body names its fix from the log. When a fix moves an interface, migrate every caller and delete the old shape in the same pull request (**principle-migrate-callers-then-delete-legacy-apis**). Schema changes and migrations go in their own pull request, because a human merges those. Tick each fix off in the decision log with its pull request.

Remove the special cases the redesign makes unnecessary, and keep the ones the system still needs. Don't go looking for bugs separately. A structural fix may fix some along the way, which is fine; say so in that pull request.

If the user chose Comments:

- Comments that restate the implementation, like `// sort first so the binary search works`, only change when it does, so they have no reason of their own to change. Remove them, even if they're phrased as a why.
- Comments about something outside the code, like `// the proxy drops websockets, so we poll`, change when that does, and the code can't show it. Keep them.
- Comments that explain a workaround in the codebase, like `// wait 100ms because the cache isn't ready yet`, only change when the problem behind the workaround does. They go when the redesign removes that problem.

The **no-comments** skill can run this pass over each pull request's diff.

If the user chose Tests, do this last, because tests are your regression safety net. A test should fail on a regression, and only then:

- Tests that repeat the implementation only change when it does, so they have no reason of their own to change. They check the same interpretation against itself, so remove them.
- Tests tied to internals break when the code changes but behavior doesn't, so they change for the wrong reason. Rewrite them to depend on behavior, which changes less.
- Tests that can't fail pass whatever the code does, so no change ever affects them. They aren't checking anything, so remove them.

Never skip, disable, or quarantine a test to get a pull request green. A failing test is either a regression you caused or a test from the list above; decide which, and say which in the pull request.

## 6. Check, and repeat until done

Have subagents search for special cases, hidden links, needless links, and surplus, one slice of the codebase each (the **swarm** skill fits). Give them the current decision log so they don't report what is already on it. Add what they find to the log, redesign, and fix. **Do not stop until there is nothing worth fixing left.**

You're done when:

- **As few special cases are left in the system as possible.** How many remain is the best measure of how close you are. Record the count in the log at the start and after each round.
- A typical change lands in one place. Rerun `cochange.mjs`; cross-folder pairs should be gone or explained.
- Every import is reasonable, and nothing imports anything more volatile than itself.
- Subagents have no issues left that are worth fixing.
- Intended behavior is the same as when you started, apart from bugs the refactor fixed. Run the full checks from step 5 again at the end and compare.

## Tips

- **Start from a skeleton:** script away the function bodies, so the whole codebase fits in context.
- **Summarize with subagents:** have them summarize parts of the codebase, so you can reason across all of it at once.
- **Check the dependency graph often:** rerun the import graph as you go.
- **Enter where leverage is highest:** start looking where the most special cases or the most co-change sit.
- **Keep the decision log current:** compaction and new sessions are less of a problem that way.
- **Use Git as evidence:** for how often pieces change, and what changes together.

## Hand off

Give the ticket, the count of special cases at the start and now, and the pull requests with the fix each one landed. Say which ones need a human to merge or a build you could not run, and what is left on the log.

## Source

Adapted from [`untangle-codebase`](https://github.com/caldoai/skills/blob/f3cf47774975a7d9fca45730babf4ff7ad765ada/skills/untangle-codebase/SKILL.md) in caldoai/skills, MIT licensed, copyright 2026 Maze. See [`LICENSE`](LICENSE). devkit added the plan checkpoint, the ticket and `needs-human` pull request flow, the decision log file, the co-change script, and links to the baseline and pstack skills.
