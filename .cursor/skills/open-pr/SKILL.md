---
name: open-pr
description: Open a pull request with the devkit body. Use when the work is ready for review.
---

# Open a PR

Use the template. The body has two parts, because Karel decides from the top and opens the rest only when he needs it.

- **The opening line** is one plain sentence on what was done, written for a person, with no heading above it. Nothing else goes above the Details block except the screenshot table.
- **The screenshot table** sits under that line, only when the diff changes something visible. Before and after side by side, plus a short video for a flow or motion. Delete the table when nothing visible changed, rather than writing N/A.
- **Details** is one `<details>` block with `<summary><b>Details</b></summary>`, after the table, with no heading of its own. It starts collapsed and holds everything else: one two-column table with the header `| Item | Summary |`, left-aligned with `:---`, and rows What, Notes, How checked, Risk, How to revert, and Related last. Keep the header that short: GitHub bolds and centers header cells, so a sentence there reads badly. Leave a blank line after `<summary>` and before `</details>`, or GitHub renders the Markdown inside as plain text.

Lines a tool requires at the very top of the body, such as an attribution line, stay above the opening line. Everything else follows this order. The body ends at `</details>`: no "Generated with Claude Code" footer or session link, even when your tool says to add one, and no `Co-Authored-By` or `Claude-Session` trailer in the commits.

There is no Why row. When the reason isn't obvious from What, give it there in a clause, in your own words. Do not quote Karel or the thread: the body outlives the conversation, and a quote reads as a transcript, not a reason. The title contains the ENG id. The body contains `Fixes ENG-xxxx` (`Closes` and `Resolves` count the same), or `Part of ENG-xxxx` when the ticket stays open, in the Related row, with the whole phrase linked to the ticket: `[Fixes ENG-1234](https://linear.app/renaissanceabc/issue/ENG-1234)`, and `<br>` between tickets. Keep the keyword inside the link text, because Policy and Linear look for the keyword followed directly by the id. `Refs`, and a bare ticket URL, do not count. Attach the pull request to the ticket, and keep that description correct while the pull request is open.

When the diff changes visible UI, put the screenshots and video from `verify-before-pr` in the table under the opening line: before and after, and a short video for a flow or motion. Desktop and web captures go one Before | After pair per row. Phone captures are tall and narrow, so put 3 or 4 in a row instead of 2, or each one is a thin strip on a wide page:

```
| Before | After | Before | After |
| --- | --- | --- | --- |
| home, before | home, after | settings, before | settings, after |
```

Label each pair in the cells or the alt text, and use one column per screen or state when there is no before. Where the repo opts into `stageshow`, use it when a staged demo fits. `show-me-your-work` writes the trail, and only Karel can start it, by typing `/show-me-your-work`. iOS evidence comes from the simulator. Evidence goes into the pull request body via `gh pr create/edit --attach './file.png#alt'` (gh 2.102+). Inline in the description, not a comment, not an external link. If `gh` is older, upgrade it. A cloud session can't attach at any gh version, because its GitHub proxy blocks GraphQL and uploads, so hand this step to a Remote Control session on Karel's Mac: it checks out the pull request branch, captures the evidence there, and runs `gh pr edit <n> --attach`. If the Mac isn't reachable, keep the table, say in its cells that the capture is pending and why, and say so in the thread.

Keep the body current. When a later commit changes behavior, UI, or scope, update the opening line, the Summary table, and re-captured screenshots and video with `gh pr edit --attach`, so the body matches the latest head.

The Risk row is low, medium, or high, and it names any risky path the diff touches: auth, oauth, billing, stripe, payments, migrations, `scripts/secrets/`, env files, release config, `.github/`, major dependency bumps. `.devkit/guarded-paths.txt` is the full list.

Create the pull request with `gh pr create`. A cloud thread opens a draft: mark it ready when the work is done, because a draft gets no Claude review and Policy keeps its auto-merge off. Do not merge it yourself, except to squash-merge one Karel asks you to merge, or one that is clean and uncontroversial: every check is green, it touches no guarded path, it has no `needs-human`, and it is not a Release PR or a promotion. Do not enable auto-merge on a risky diff or when it should wait for Karel. Add `needs-human` in that case: a feature, a change to what a user sees or does, or anything beyond what Karel explicitly asked for. A chore, a fix, or a small change Karel deliberately asked for auto-merges. When unsure, add it and say why in the body. Do not request Karel as reviewer or set him as assignee: `needs-human` with auto-merge off is how a pull request waits for him. A Release PR and a promotion into `main` always carry `needs-human`, and Karel merges both by hand.

## Writing the body

Karel reads the body cold, often hours later and between other work, so write it for a reader who was not in the session.

- The opening line says what was done and what it means for the person merging, in one sentence. The steps you took are not the result, and they belong in Details if anywhere.
- Use full sentences and the words the repo uses. Do not use labels you made up during the work, arrow chains, or abbreviations nobody defined.
- Say what you checked and how, and say plainly what you did not check. "Not checked: the Safari flow" is more useful than silence.
- What says what changed in the code, and Notes says what the reviewer should know that the diff doesn't show: what was not checked, follow-ups, decisions made along the way. Both are for the reader, not a log of the session.
- Keep every row to a line, two at most joined with `<br>`, because a Markdown table cell can't hold a list or a blank line. Delete a row that has nothing useful to say rather than filling it.
