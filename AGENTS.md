# Montessori Keyboard

An iOS and iPadOS keyboard for young learners modelled on the Montessori moveable alphabet (`apps/ios`, native Swift), and its website (`apps/site`, a static Next.js export). Open source, MIT. [README.md](README.md) has the layout and setup.

Checks: `bun run lint`, `bun run format:check`, `bun run typecheck`, `bun run test`. lefthook runs them on commit and push, and each failure says how to fix it. Swift needs macOS (`bun run ios:test`, `bun run lint:swift`); in a cloud session, open a pull request and read its `iOS` workflow run instead.

## Pull requests

- Never request Karel as reviewer or assignee. Never merge, except a squash-merge Karel asks for or a clean one: every check green, no guarded path, no `needs-human`, not a Release PR or a promotion. Promotions into `main` deploy production and are always his.
