---
name: verify-before-pr
description: Check the change before opening a pull request. Use when work is about to be pushed.
---

# Verify before PR

Run the repo's tests. If a workflow file changed, run actionlint on it.

For a UI change, exercise the flow in a browser. Capture before and after screenshots, and a short video when the change is a flow or motion. Where the repo opts into `stageshow`, use it when a staged demo fits. `show-me-your-work` writes the trail, and only Karel can start it, by typing `/show-me-your-work`. iOS evidence comes from the simulator. A screenshot of the first paint is not the check. When a later commit changes behavior, UI, or scope, capture again.

Evidence goes into the pull request body via `gh pr create/edit --attach './file.png#alt'` (gh 2.102+). Inline in the description, not a comment, not an external link. If `gh` is older, upgrade it. A cloud session can't attach at any gh version, because its GitHub proxy blocks GraphQL and uploads, so hand this step to a Remote Control session on Karel's Mac: it checks out the pull request branch, captures the evidence there, and runs `gh pr edit <n> --attach`. If the Mac isn't reachable, say so in the screenshot table under the opening line and in the thread. When a later commit changes behavior, UI, or scope, update the body with `gh pr edit --attach`, so the body matches the latest head.

Say what you ran in the How checked row of the Summary table in Details, including the command and the result.
