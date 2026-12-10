# Design

The look and feel decisions Karel made, and why. The values themselves live in the code: colors in `Palette` (`apps/ios/Sources/UI/Theme.swift`) and the site's CSS tokens, bead colors in `BeadStair` (`apps/ios/Sources/Core/Beads.swift`), sizes next to the views that use them. `bun run lint` holds the rules a script can check.

## Tiles

- Vowels are blue and consonants red, "y" included in red, as in the classroom box.
- ABC order is `abcdefghij`, `klmnopqrs`, `tuvwxyz`: the same 10/9/7 shape as QWERTY, so switching order moves no key. With capitals off, shift's slot stays empty, so nothing moves either.
- A pressed tile keeps its color. Only shift, when on, gets the pale face, and it stays raised.
- **Every key that types a character lifts a copy of its tile while pressed: letters, digits and marks alike.** Shift, delete, return, 123, globe and space don't lift.
  Why: one press behavior for every typing key (_inferred_). On iPad the 60pt lift is clipped over the top row (see `apps/ios/Proofs/layout.py`, ENG-2967); fix the clip, don't drop the lift.
  <!-- 2026-11-30: Karel picked "digit and mark keys lift like letters" (ENG-2627) -->

## Strip

- The strip never shows helper text, and never autocorrects. Holding a tile opens its phonograms in a popup over the tile, like Apple's accent picker.
- **Rhymes never shows the word being typed, as tiles or as text, not even while there are no rhymes.** Only Word mat, which a grown-up picks in Settings, shows the last word as tiles.
  Why: Karel: showing the typed word as tappable tiles is "confusing for kids".
  <!-- 2026-11-18: rejected the typed-word-as-tiles strip direction -->

## Type

Allo everywhere, with its learner forms always on (single-storey a, tailed l, serifed I), baked into Allo Learner by `scripts/learner-fonts.py`. App text follows Dynamic Type; keyboard tiles keep a fixed size, like Apple's keys. Playwrite US Trad only for cursive tiles.

## Icon

Three tiles stacked as a triangle, a on top and b c below, drawn by `scripts/icons.py`, with a faint wood grain and letters that look cut in. Maple only: one icon for light and dark mode.

## App

- **The main button (`PrimaryButton`, `Components.swift`) is 52pt tall on every device and page, iPad included.**
  Why: it reads as one button wherever it appears (_inferred_, from the code comment).
  <!-- 2026-11-30: Karel picked "main button 52pt everywhere" (ENG-2627) -->
