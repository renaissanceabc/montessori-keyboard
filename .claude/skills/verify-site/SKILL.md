---
name: verify-site
description: "Launch and drive montessorikeyboard.com (apps/site, the static Next.js export) in a real Chromium to prove a site change works the way a visitor sees it: pages, the Try it keyboard, the demo tabs, FAQ, the appearance switch. Use before a site pull request, when asked to check or screenshot the site, or when a site behavior needs proof beyond vitest."
---

# Verify the site

The site is a static export: `next build` writes `apps/site/out/`, and Vercel serves it with clean URLs and the headers in `apps/site/vercel.json`. This skill builds that export, serves it locally the same way (clean URLs, `/guide` redirect, `404.html`, the CSP), and drives it with Playwright. Everything runs through one helper:

```sh
S=.claude/skills/verify-site/scripts/site.sh   # or .cursor/skills/verify-site/scripts/site.sh
```

Run it from anywhere inside the checkout. It finds the repo root with git.

The iOS keyboard and companion app are the other surface. They need a Mac; see `verify-ios`.

## Launch

Prerequisites: `bun install` at the repo root (in a cloud session, empty `bunfig.toml` for the install as `AGENTS.md`'s devkit notes say, then restore it), and Playwright resolvable with `require('playwright')`. It is not a repo dependency: it comes from the machine's global node modules. Never run `playwright install` in a cloud session.

```sh
$S launch                  # bun run --cwd apps/site build, then serve out/ on 127.0.0.1:4320
$S launch --port 4330      # another port when 4320 is taken
$S launch --no-build       # serve the existing out/ (doctor warns if apps/site changed since the last build)
RUN_ID=faq-fix $S launch   # name the evidence folder (default: UTC timestamp)
```

Ready is the line `READY url=http://127.0.0.1:4320 run=<run id> evidence=/tmp/verify-site/evidence/<run id> pid=<pid>`. Launch prints it only once `/` answers from this process with the build it just made (checked by the `X-Verify-Site-Build` header), not just when the port opens. The build takes about 10 seconds. There is no database, seed data, auth or env file: the site has none.

Isolation: one instance per checkout. State lives in `/tmp/verify-site/state/<checkout key>/`, so sibling worktrees can each run one on their own port. Launch refuses when this checkout already has a live instance, and refuses a port something else holds; it never kills to make room. Do not run `bun run build` in the same checkout while an instance is serving: it rewrites `out/` under the server.

`next dev` (`bun run dev:site`, port 3020) also works for a quick look, but it is not what ships: no CSP, no `/guide` redirect, dev-only overlays and a rewrite of `apps/site/AGENTS.md`. Prove behavior on the export.

## Doctor

```sh
$S doctor
```

Read-only. Run it first, and again whenever anything looks off. Each line is `PASS`, `WARN` or `FAIL`; the exit code is 1 on any `FAIL`. It checks that the pid in state is alive and is `serve.mjs` on this checkout's `out/`, that the port answers from that `out/` (`X-Verify-Site-Root`), that the served build id matches the one on disk, that `apps/site` has not changed since the build (WARN: stop and launch again), that the `vercel.json` CSP is applied, that every page in `lib/nav.ts` returns 200, and that Playwright can launch Chromium.

## Drive

```sh
$S drive --name <journey> [--mobile] [--scheme dark] [--width 1440 --height 900] [--reduced-motion] -- '<step>' '<step>' ...
```

One fresh Chromium per drive, so state (typed text, an open popup, `localStorage`) lasts only within one drive. Put a whole journey in one call. Each step is one shell argument; double-quote names with spaces inside it: `'click button "Skip to content"'`.

| Step                                       | Does                                                                                                  |
| ------------------------------------------ | ----------------------------------------------------------------------------------------------------- |
| `goto <path> [status]`                     | open a page, wait for the network to settle; `goto /nope 404` asserts the status                      |
| `reload`                                   | reload the page                                                                                       |
| `scope <selector>` / `scope`               | limit later lookups to one region (`role=group[name="Order"]`, `css=.mk-live`); bare `scope` resets   |
| `click <role> <name>`                      | click by ARIA role and exact accessible name                                                          |
| `click-text <text>`                        | click by exact text (FAQ questions are `<summary>`, which has no role)                                |
| `focus-text <text>`                        | move keyboard focus to the control holding that text, for a `press` after it                          |
| `tap <role> <name>`                        | touch tap (with `--mobile`)                                                                           |
| `hold <role> <name> [ms]`                  | press and hold, default 700ms, then release                                                           |
| `press <key>`                              | a keyboard key: `Tab`, `Enter`, `Escape`                                                              |
| `scroll <role> <name>`                     | scroll into view                                                                                      |
| `expect <role> <name>`                     | visible within 5s                                                                                     |
| `expect-none <role> <name>`                | none visible                                                                                          |
| `expect-attr <role> <name> <attr> <value>` | polls up to 5s, for state that lands after a scroll or transition (`aria-pressed`, `aria-current`)    |
| `expect-focus <role> [<name>]`             | that element has keyboard focus; bare `main` for the content region                                   |
| `expect-text <text>`                       | visible text containing it, within the scope                                                          |
| `expect-url <path>` / `expect-title <t>`   | where the page is, waiting for a client-side navigation                                               |
| `shot <name> [full]`                       | screenshot, viewport or full page, after finite animations land (up to 2s)                            |
| `aria <name>`                              | ARIA snapshot of the scope, or `<main>` when no scope is set                                          |
| `wait <ms>`                                | last resort; prefer an `expect`                                                                       |

Stable handles on this site: the sidebar is `role=navigation[name="Site"]`; the appearance switch is `role=group[name="Appearance"]` with buttons `System`, `Light`, `Dark` (`aria-pressed`); the Overview demo tabs are `role=group[name="Show"]`; the Try it keyboard is `css=.mk-live` (a `<figure>` with no accessible name, the one place a class is the handle), with its `Order` and `Letters` groups and the `Rhymes` group. Feature files in `features/` give each journey's exact steps.

Every drive also watches the whole page: a request to any other host, an uncaught page error, or a console error (a CSP violation is one) fails the drive with exit 2 even when every step passed, because the site promises it asks no other host for anything. `--allow-console-errors` excuses console errors only, and only when the journey is about something else; say so in the report.

## Evidence

Each drive writes to `/tmp/verify-site/evidence/<run id>/<journey>/`:

- `steps.log`: every step with ok or FAIL, the URL, timing, and `RESULT PASS` or `RESULT FAIL`
- `<name>.png` and `<name>.aria.txt` from `shot` and `aria`
- `failure.png` and `failure.aria.txt` when a step fails, so a failure carries its own picture
- Driving the same journey name again in one run replaces its folder; use a new name to keep both.
- `network.json` (every request with status and whether it stayed on the origin), `console.log`, `summary.json`

Proof standards:

- Drive the real visitor path: click the sidebar link, hold the tile, open the question. Never set React state, `localStorage` or `data-theme` by script to reach a state.
- Capture the action and the resulting state: a `shot` or `aria` before and after the step that matters, not only the last screen. After a click that navigates, assert the new page (`expect-url`, a heading) before the `shot`, or the picture can be of the old one.
- Assert the side effect, not only what is drawn: the URL after a navigation, `aria-pressed` after a choice, the pinned theme surviving a `reload`, the typed text in the `Typed so far` live region.
- No mocks: the export is the production artifact, and `serve.mjs` applies the same `vercel.json` headers and redirect Vercel does. What it does not reproduce: HTTPS, HSTS, and Vercel's edge caching.
- A UI change for a pull request needs screenshots at 390px (`--mobile`) and 1440px, light and dark (`--scheme dark`), per `apps/site/AGENTS.md`.
- Report the journey name, the run id and the evidence path with every claim.

## Cleanup

```sh
$S stop
```

Stops the server this checkout's `launch` started (it checks the pid's command line names `serve.mjs` and this `out/` before killing, and never kills by name), and removes `/tmp/verify-site/state/<checkout key>/`. It never touches `/tmp/verify-site/evidence/`; it prints the evidence folder and its file count as its last line, so a run can confirm the proof survived. `apps/site/out/` is gitignored build output and stays. Run `stop` after every failed attempt too, so a broken run does not hold the port.

## Helpers

All in `scripts/`, all executable:

- `site.sh` is the entry point: `launch`, `doctor`, `drive`, `env`, `stop`. `eval "$($S env)"` sets `URL`, `RUN_ID` and `EVIDENCE` in your shell.
- `serve.mjs` is the static server `launch` starts: `node scripts/serve.mjs --root apps/site/out --port 4320 --vercel apps/site/vercel.json`. No dependencies. It logs each request to `/tmp/verify-site/state/<key>/serve.log`.
- `drive.mjs` is the Playwright driver behind `site.sh drive`. Run it through `site.sh`, which hands it the URL and evidence folder.

## Feature map

[`features/README.md`](features/README.md) indexes one file per visitor-facing feature, with the exact steps to drive each. A proof covers every entry point the feature file lists. When the site changes, keep the map honest with `/maintain-verification-skill` (Karel starts it).
