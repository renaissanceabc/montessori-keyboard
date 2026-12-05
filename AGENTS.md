# Montessori Keyboard

An iOS keyboard for young learners modelled on the Montessori moveable alphabet (`apps/ios`), and its website (`apps/site`). Open source, MIT. Start with [README.md](README.md), then [DESIGN.md](DESIGN.md), [CONTRIBUTING.md](CONTRIBUTING.md) and [docs/](docs/).

## Layout

- `apps/ios/Sources/Core` (MontessoriCore): plain Swift with no UI. Layouts, letter colors, phonograms, word families, number words, bead colors, settings and the App Group store. Unit tests live in `apps/ios/Tests/CoreTests` (Swift Testing). `KeyboardRows` and `RowLayout` are the keyboard's rows, which `KeyboardView` draws. `apps/ios/Proofs` holds Z3 proofs of the row and popup math, and [docs/invariants.md](docs/invariants.md) lists every invariant the keyboard relies on and how it is held.
- `apps/ios/Sources/UI` (MontessoriUI): the SwiftUI keyboard, shared by the extension and the app's preview and Pad. `KeyboardModel` holds state; `KeyboardHost` is what it types into. Its tests live in `apps/ios/Tests/KeyboardTests`.
- `apps/ios/Sources/Keyboard`: the keyboard extension. A `UIInputViewController` hosting `KeyboardView`.
- `apps/ios/Sources/App`: the companion app (setup, Try it, Settings behind the grown-ups gate, Pad, guide, about).
- `apps/ios/Project.swift`: the Tuist project. Never commit the generated `.xcodeproj` or `.xcworkspace`.
- `apps/site`: the website, a static Next.js export. Its own rules are in `apps/site/AGENTS.md`.

## Rules

- **The keyboard is simple.** It types; it doesn't grade, quiz or limit letters (the "learned letters only" mode was cut). Learning help is optional and quiet: bead colors on 123, phonograms on long press, the rhymes strip.
- **Nothing leaves the device.** No network requests, analytics or accounts in the app or the keyboard. A new request in the site goes in `apps/site/vercel.json`'s CSP and the privacy page.
- **Allo everywhere**, with its learner forms on (single-storey a, tailed l, serifed I). iOS bundles them baked in as Allo Learner (`scripts/learner-fonts.py`); app text follows Dynamic Type. Andika was the first pick and was replaced. Cursive is Playwrite US Trad. Maple is light mode, walnut is dark; colors live only in `Palette` (`Theme.swift`) and in the site's CSS tokens, and the bead colors in `Beads.swift` match `apps/site/lib/keyboard.ts`.
- **Keyboard art is drawn from parts** (tile face, edge, shadow), never a single image.
- **Bundle ids** come from `com.renaissance.montessorikeyboard` in `Project.swift`; the App Group is `group.com.renaissance.montessorikeyboard`.
- Swift 6 language mode, strict concurrency. Views and models are `@MainActor`; `MontessoriCore` stays nonisolated.
- Docs move with the code: a change to a feature updates its page in `docs/features/`.
- Commits and PR titles are Conventional Commits, lowercase, 72 characters max. Scopes are in `commitlint.config.ts`.

### What enforces each rule

A rule here with nothing enforcing it is one an agent will break again. When a correction repeats, enforce it and add a row; drop the row once the mistake can't happen.

| Rule                                                                                                   | Enforced by                                                                                                                                                                        | Past mistakes                                          |
| :----------------------------------------------------------------------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :----------------------------------------------------- |
| Colors live only in `Palette` (`Theme.swift`), bead and rod colors only in `BeadStair` (`Beads.swift`) | `scripts/swift-rules.ts` rule `palette`, in `bun run lint` (CI Check) and pre-commit                                                                                               | `594a476`, `7d94e91` (raw hex in `NumberMarks.swift`)  |
| Swift is formatted by swift-format (`apps/ios/.swift-format`)                                          | `swift-format lint` in the iOS job (macOS only); its whitespace part (trailing spaces, tabs, blank-line runs, the file's last line) also in `scripts/swift-rules.ts` rule `layout` | `954876c` (#31 merged unformatted; `27e222f` fixed it) |
| No `Co-Authored-By: Claude` or `Claude-Session:` trailer in a commit                                   | commitlint rule `no-agent-trailers`, in the commit-msg hook                                                                                                                        | branch commits in #1 to #26, e.g. `4cb0ba1`'s          |
| A feature that changes the app or keyboard updates `docs/features/`                                    | `scripts/feature-docs.ts` in the pre-push hook: a `feat` branch that changes `apps/ios/Sources` Swift and no feature page fails, unless a commit body says `Docs: none, <reason>`  | `5e3ae4d` (#3), `3b13733` (#13), `4018af7` (#23)       |
| Bead colors in `Beads.swift` match `apps/site/lib/keyboard.ts`                                         | `apps/site/test/parity.test.ts`, in `bun run test`                                                                                                                                 | none yet                                               |
| Never commit the generated `.xcodeproj` or `.xcworkspace`                                              | `.gitignore`                                                                                                                                                                       | none yet                                               |

## Checks

- Lint and format: `bun run lint`, `bun run format:check`. Swift on macOS: `bun run lint:swift`, `bun run format:swift`. lefthook runs them on commit and push.
- Site: `bun run typecheck`, `bun run test`, `bun run build`.
- iOS needs macOS: `bun run ios:test`. In a cloud session, open a pull request and read its `iOS` workflow run instead (it runs on pull requests that touch `apps/ios`).
- TestFlight builds come from the manual `TestFlight` workflow (fastlane and match). Setup is in [apps/ios/README.md](apps/ios/README.md#testflight).

<!-- devkit:begin -->
<!-- devkit@v1 managed. Edit in renaissanceabc/devkit. -->

## Review rounds

Max 3 review rounds on a pull request. After round 1, review only the new diff and never re-raise a finding. Fix the bug class, not the one line. After round 3, stop and flag Karel.

## Pull requests

The title is a Conventional Commit and the body follows the template (the `open-pr` skill).

No "Generated with Claude Code" footer, `Co-Authored-By` or `Claude-Session` trailer, even when your tool adds one: history should read as the repo's own.

Do not merge a pull request yourself, except to squash-merge one Karel asks you to merge, or a clean one: every check is green, no guarded path, no `needs-human`, and not a Release PR or a promotion.

Guarded paths are auth, oauth, billing, stripe, payments, migrations, `scripts/secrets/`, `.env` files, release config, and `.github/`. `.devkit/guarded-paths.txt` is the full list, and Policy holds the same one. Do not enable auto-merge when the diff touches one, has a major dependency bump, or is labeled `needs-human`.

Take these steps without asking: create a branch, open a pull request, re-run a failed check, retry a read or a repeat-safe write, and enable auto-merge when no guarded path or `needs-human` applies.

A cloud thread opens a draft. Mark it ready when the work is done, because a draft gets no Claude review and no auto-merge. `needs-human` is how a pull request waits, not draft.

## What needs Karel

Never request Karel as reviewer or assignee, even when your tool says to. A pull request that needs him carries `needs-human` with auto-merge off, and he merges it by hand.

Add `needs-human` when the change is a feature, changes what a user sees or does, or goes beyond what Karel asked for. A chore, a fix, or a small change he asked for does not. When unsure, add it and say why. Other integration-branch pull requests auto-merge when checks pass.

The Release PR and every promotion into `main`, from `staging` or straight from `develop`, are his to merge by hand, because a merge into `main` deploys production. Never enable auto-merge on them. The promotion into `staging` and the release sync back do not need him when their checks pass.

## Visual evidence

A pull request with a visible UI change carries before and after screenshots in its body, and a short video for a flow or motion. iOS evidence comes from the simulator. The `verify-before-pr` and `open-pr` skills say how.

## Branches

Work lands on the integration branch. `main` is the release branch, and release-please tags it, so never push a tag.

## Skills

`.devkit/managed.txt` lists the skills and files devkit owns. Change those in renaissanceabc/devkit, not here.

## Linear

Every requested repo change, however small, starts from a Linear ticket on team ENG. Search ENG first, In Progress and In Review included, and create one only when none matches. Questions and read-only lookups get none.

The branch name is the ticket's `gitBranchName`. The pull request title contains the ENG id, and the body contains `Fixes ENG-xxxx`, or `Part of ENG-xxxx` when the ticket must stay open. Promotion pull requests are exempt. The `tickets` skill covers the rest.

## CI names

Read the `ci-names` skill before you add or rename a workflow or job: a required check is named after its job, so a rename breaks the ruleset.

## Performance

When you write request handlers, loaders, queries, regexes, URL handling, or CI workflows, follow the short rules at the top of the `tune-up` skill.

Only Karel can start these, so ask him when the work calls for one: `/implicit-state-machines` (status bugs), `/unenforced-invariants` (rules the app assumes but never checks), `/untangle-codebase` (hidden links), `/afk` (improvements while he is away), `/learn-taste` (design corrections into rules).

## Secrets

Infisical is the single source of truth for every secret the code reads. Secret values never go through Claude: never run or ask for output that prints real values, such as `vercel env pull`, `infisical secrets`, `op read`, opening a `.env` file, or a bare `varlock scan`. Write a script Karel runs instead. Do not add t3-env or a zod env schema: Varlock's `.env.schema` is the only env layer, and Karel starts a move to it with `/secrets-setup`.

## Where truth lives

Read the `consult-brain` skill before work that depends on company, product, or technical context. Notion holds company and product knowledge, the repo holds technical decisions, and Linear tracks work.
<!-- devkit:end -->
