# iOS verification map (DRAFT)

> DRAFT, never executed. Every recipe here was written from source on Linux. Prove `verify-ios` on a Mac before trusting any of it, and correct this map from what the simulator actually shows.

This directory is the maintained source for verifying what a child or grown-up sees and does in the Montessori Keyboard app and its keyboard. Read the index before driving, then use the matching feature file as the recipe.

## Baseline preconditions

- A Mac with Xcode 26, `mise install` and `bun install` done at the repo root, and idb installed for any step that taps.
- `$I` is `.claude/skills/verify-ios/scripts/ios.sh` (or the `.cursor/skills/` copy).
- `$I launch` printed `READY` for a build of the code under test, and `$I doctor` shows no `FAIL`.
- The run simulator is the one `launch` created (`verify-ios-<run id>`). Never drive a simulator this run did not create.
- A fresh run simulator has a fresh app: not onboarded, default settings (ABC, print, lowercase only, phonograms on, Rhymes strip, Beads), keyboard not added in Settings.

## Driving conventions

- Prefer VoiceOver labels through `$I ui tap-label` and `$I ui hold-label`. Fall back to `$I ui tap <x> <y>` only with the `ui describe` dump that gave the point saved as evidence.
- Type on the Pad (`$I open pad`), where the real `KeyboardView` types into a page with no host app in the way. Use the extension in another app only for what only the extension does.
- Settings changes go through Settings, behind the gate, as a grown-up would. `-screen settings` reaches it without the gate for screenshots.
- Relaunching (`open`, `open-flow`) restarts the app; anything typed is gone.

## Proof and skip reporting

- UI proof is a `shot` and a `ui describe` taken after the action, plus the same pair before it when the change is the point.
- Text proof is the Pad page's label in the `ui describe` dump (`Empty page` or the typed text).
- Visual-only proof (bead colors, cursive shapes, maple versus walnut) is the screenshot; name it in the report.
- Report the run id and the evidence path (`/tmp/verify-ios/evidence/<run id>/`) with every claim.
- A step that idb could not do is reported with the command and its error, never as verified through a debug screen.

## Feature entry contract

Each feature file starts with an H1 title and one paragraph describing the user-visible behavior. It then uses exactly four H2 sections in this order: `Sub-features`, `How to get to it (user POV)`, `Driving it with ios.sh`, and `Gotchas`. The driving section starts with `Preconditions:` and pairs each user action with an exact command and an observable result.

## Features

- [Typing](./typing.md) covers letters, space, delete, return and shift on the Pad and in another app through the extension.
- [Order and letter shapes](./order.md) covers ABC or QWERTY and print or cursive, set in setup or Settings.
- [Phonograms](./phonograms.md) covers the long-press popup and typing a letter team.
- [Rhymes strip](./rhymes-strip.md) covers the rhymes for the last word, swapping one in, Word mat and Quiet.
- [Numbers and bead colors](./numbers-beads.md) covers the 123 layer and its Beads, Rods and Plain styles.
- [Grown-ups gate](./grown-ups-gate.md) covers unlocking Settings with the spelled number and locking again.
- [Pad](./pad.md) covers opening the blank pad from Settings, typing on it and clearing it.
