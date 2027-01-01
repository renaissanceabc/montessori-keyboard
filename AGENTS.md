# Montessori Keyboard

An iOS and iPadOS keyboard for young learners modelled on the Montessori moveable alphabet (`apps/ios`, native Swift), and its website (`apps/site`, a static Next.js export). Open source, MIT. [README.md](README.md) has the layout and setup.

Checks: `bun run lint`, `bun run format:check`, `bun run typecheck`, `bun run test`. lefthook runs them on commit and push, and each failure says how to fix it. Swift needs macOS (`bun run ios:test`, `bun run lint:swift`); in a cloud session, open a pull request and read its `iOS` workflow run instead.

## Tests

Cover a behavior that can break. For a fix, show the failure first and extend the nearest test. Remove a duplicate only when another assertion catches the same regression. Reproduce flakes and fix the cause. Keep slow integrations in CI and fast checks local.

When a site test reads outside its package, add the file to the test inputs in `apps/site/turbo.json` and verify a change invalidates a warm run. Keep raw inputs for tests that read source text.

Use `bun scripts/site-tests.ts HEAD` for affected checks on local edits. The selector can skip a standalone prose edit in a site test. If a test starts reading another test file as raw text, exclude that input from the shortcut. Run `bun run test` for the full suite.

## Pull requests

- Never request Karel as reviewer or assignee. Never merge, except a squash-merge Karel asks for or a clean one: every check green, no guarded path, no `needs-human`, not a Release PR or a promotion. Promotions into `main` deploy production and are always his.
