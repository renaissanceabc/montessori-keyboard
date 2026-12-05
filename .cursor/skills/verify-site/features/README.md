# Site verification map

This directory is the maintained source for verifying what a visitor to montessorikeyboard.com can see and do. Read this index before driving the site, then use the matching feature file as the recipe.

## Baseline preconditions

- `bun install` has run at the repo root, and Playwright resolves with `require('playwright')`.
- `$S` is `.claude/skills/verify-site/scripts/site.sh` (or the `.cursor/skills/` copy).
- `$S launch` printed `READY` for a build of the code under test, at `http://127.0.0.1:4320` unless another port was passed.
- `$S doctor` shows no `FAIL` and no `WARN` about `apps/site` changing since the build.
- Never drive an instance this checkout's `launch` did not start, such as a `next dev` someone left running.

## Driving conventions

- Every drive starts a fresh browser at the default 1440 by 900 in light mode, with nothing in `localStorage`. A journey is one `$S drive` call.
- Prefer ARIA roles and accessible names. The one class handle is `css=.mk-live`, the Try it keyboard, which has no accessible name.
- Scope before a lookup when a name repeats on the page: `Numbers` is both a demo tab and the Try it keyboard's 123 key, and `Pause the animation` appears once per demo.
- Treat every step as literal. Accessible names are exact and case-sensitive.
- Run the phone width with `--mobile` (390 by 844, touch) and dark with `--scheme dark`.

## Proof and skip reporting

- A drive passes only with `RESULT PASS` in its `steps.log`. Exit 2 means the steps passed but the page asked another host for something, threw, or logged a console error: that is a failure.
- UI proof is an ARIA snapshot and a screenshot of the state, taken in the same drive as the action that made it.
- State proof is a second view of it: `aria-pressed` after a choice, `aria-current` after a navigation, the theme after a `reload`.
- Report the journey name, run id and evidence path (`/tmp/verify-site/evidence/<run id>/<journey>/`) with every claim.
- An entry point you could not reach is reported with the step that failed and its `failure.png`, never as verified through a different entry point.

## Feature entry contract

Each feature file starts with an H1 title and one paragraph describing the visitor-visible behavior. It then uses exactly four H2 sections in this order.

1. `Sub-features` lists short IDs with one line for each behavior.
2. `How to get to it (user POV)` lists every visitor entry point.
3. `Driving it with site.sh` starts with `Preconditions:` and uses labeled bullets that pair each visitor action with an exact step and observable result.
4. `Gotchas` lists traps that can waste or invalidate a verification run.

Keep implementation details out of the map. Name only visitor paths, stable handles, required state, steps, and observable proof.

## Features

- [Try it keyboard](./try-it-keyboard.md) covers typing, phonograms on a hold, rhymes, 123 with bead colors, and the order and letter-shape switches on Overview.
- [Demo tabs](./demo-tabs.md) covers Overview's animated phone, its tabs, pause, and the reduced-motion still.
- [Navigation](./navigation.md) covers the sidebar pages, the Features sections, the skip link, the `/guide` redirect, the not-found page, and the phone-width bar.
- [FAQ](./faq.md) covers opening and closing the questions and the links in the answers.
- [Appearance](./appearance.md) covers the System, Light and Dark switch and that a pinned look survives a reload.
