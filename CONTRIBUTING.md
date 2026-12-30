# Contributing

Thanks for helping. Montessori Keyboard is small on purpose, so start with [AGENTS.md](AGENTS.md) and [DESIGN.md](DESIGN.md). They apply to people too. The short version: the keyboard only types, nothing leaves the device, and every color lives in `Palette` (`apps/ios/Sources/UI/Theme.swift`). `bun run lint` checks the rest.

## Running it

[README.md](README.md#getting-started) has the setup. To run on your own iPhone, see [apps/ios/README.md](apps/ios/README.md#on-your-own-device).

## Branches and pull requests

- Branch from `develop` and open your pull request into `develop`. `main` is the release branch, and releases are tagged automatically.
- Keep a pull request to one change. If it changes what someone sees, add before and after screenshots.
- Docs move with the code. A change to how a feature works updates its page in [docs/features](docs/features) in the same pull request.

### Read-only branch inventory

From the repository root with Python 3.9+, recent Git (with `--no-lazy-fetch`) and GitHub CLI authenticated for read access, run `python3 -B scripts/branch_inventory.py`. Use the original GitHub repository as `origin`. The command reads GitHub twice to detect changes and prints JSON locally. Keep the output private because it includes checkout paths. It never fetches Git objects, prunes, deletes or updates refs.

- `remote` matches current branch names and full commit IDs against all PR pages. `absent` means no matching PR. Multiple matches or changed tips are `moved/reused`. A single exact match can be `open` or `closed-unmerged`. For `merged`, the recorded merge must have the PR head as its second parent and be on the current base. Squashes, rebases and uncertain evidence remain `unknown`.
- `local` shows ahead and behind counts against cached upstream refs. Check stale refs and unpushed work separately. `worktrees` includes detached and locked checkouts. Even ignored files count as local work.
- Every row stays on hold. A failed section produces an error and a nonzero exit. Treat the entire snapshot as stale if anything changes. Before any action, rerun the report, verify ownership and activity directly with the owner, check shared branches, protection and dependent PRs, and obtain separate authorization for the exact target. A merge alone never authorizes cleanup.

Run the offline tests with `python3 -B -m unittest discover -s scripts -p test_branch_inventory.py`.

## Commit messages

Commits and pull request titles are [Conventional Commits](https://www.conventionalcommits.org): `type(scope): subject`, lowercase, imperative, 72 characters at most.

```
feat(keyboard): show phonograms in a popup above the held tile
fix(app): keep the settings title inline above the pinned tray
docs: explain the word mat
```

- **Types:** `feat`, `fix`, `docs`, `refactor`, `test`, `chore`, `ci`, `perf`, `build`, `style`, `revert`.
- **Scopes:** `ios`, `keyboard`, `app`, `kit`, `site`, `icons`, `docs`, `ci`, `deps`. A scope is optional.
- A body is optional, and at most 10 short lines.

`bun install` turns on the git hooks ([lefthook.yml](lefthook.yml)). The commit-msg hook checks this (`commitlint.config.ts`). Skip the hooks once with `git commit --no-verify`.

## Checks

The hooks run most of these for you. Before a commit, they lint and format the staged files: `bun lint` and `bun fmt` for the site, docs and config, swift-format and SwiftLint for Swift (on a Mac with Xcode and `mise install`). Before a push, they run lint, format, typecheck and tests.

|                    |                                                                 |
| ------------------ | --------------------------------------------------------------- |
| Lint, format       | `bun run lint`, `bun run format` (`format:check` to only check) |
| Swift lint, format | `bun run lint:swift`, `bun run format:swift` (macOS)            |
| Site               | `bun run typecheck`, `bun run test`, `bun run build`            |
| iOS (macOS)        | `bun run ios:test`                                              |

CI runs lint, format and the site checks on every pull request, and lints, builds and tests the iOS app on pull requests that touch `apps/ios`.

## Security and privacy

The app and the keyboard make no network requests and collect nothing, and contributions have to keep it that way. To report a security problem, email [support@montessorikeyboard.com](mailto:support@montessorikeyboard.com) instead of opening a public issue.

## License

Contributions are under the [MIT License](LICENSE), like the rest of the project.
