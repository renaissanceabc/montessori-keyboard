# Montessori Keyboard

An iOS and iPadOS keyboard for young learners modelled on the Montessori moveable alphabet (`apps/ios`, native Swift), and its website (`apps/site`, a static Next.js export). Open source, MIT. [README.md](README.md) has the layout and setup.

Checks: `bun run lint`, `bun run format:check`, `bun run typecheck`, `bun run test`. lefthook runs them on commit and push, and each failure says how to fix it. Swift needs macOS (`bun run ios:test`, `bun run lint:swift`); in a cloud session, open a pull request and read its `iOS` workflow run instead.

<!-- layer: domain -->

## Product

- The keyboard only types. It doesn't grade, quiz or limit letters. Learning help stays optional and quiet: bead colors on 123, phonograms on long press, the rhymes strip. Ask Karel before adding anything that teaches or tests.
- [DESIGN.md](DESIGN.md) holds the look and feel decisions Karel made, with why. Follow them, and add the next one he makes there.
- A change to how a feature works updates its page in [docs/features/](docs/features/).

<!-- layer: process -->

## Pull requests

- Every requested repo change starts from a Linear ticket on team ENG: search ENG first, create one only when none matches. The pull request title contains the ENG id, and the body says `Fixes ENG-xxxx` (or `Part of`).
- Titles are Conventional Commits, like commits. The body follows `.github/pull_request_template.md`, with before and after screenshots when something visible changed (the `verify-ios` and `verify-site` skills take them). No "Generated with Claude Code" footer.
- A cloud thread opens a draft, and marks it ready when the work is done.
- Add the `needs-human` label, with auto-merge off, when the change is a feature, changes what a user sees or does, or goes beyond what Karel asked for. Otherwise enable auto-merge when no guarded path (`.devkit/guarded-paths.txt`) is touched.
- Never request Karel as reviewer or assignee. Never merge, except a squash-merge Karel asks for or a clean one: every check green, no guarded path, no `needs-human`, not a Release PR or a promotion. Promotions into `main` deploy production and are always his.
- Max 3 review rounds. After round 1, review only the new diff and never re-raise a finding.
- When an agent repeats a mistake, add a check to `scripts/swift-rules.ts`, `scripts/repo-rules.ts` or a test, rather than a line here.
