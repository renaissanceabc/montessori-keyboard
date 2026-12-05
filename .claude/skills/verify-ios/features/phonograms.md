# Phonograms

Holding a tile that has letter teams (s, c, t, a, e, i, o and more) opens a popup over it, like Apple's accent picker, with the letter and its teams (sh, ch, th, ai, igh). Sliding to one and lifting types it. A letter with no teams just types when lifted. Grown-ups can turn phonograms off in Settings.

## Sub-features

- `phono-open` opens the popup after a 400ms hold on a tile with teams.
- `phono-pick` types the team chosen and closes the popup.
- `phono-none` types the letter when the tile has no teams, however long it was held.
- `phono-edge` places the popup on both sides of the letter near the right edge.
- `phono-off` stops the popup when Phonograms on long press is off.

## How to get to it (user POV)

- Press and hold a tile on the keyboard (Pad, preview, or extension).
- Settings › Learning › `Phonograms on long press`.

## Driving it with ios.sh

Preconditions:

- Baseline preconditions from the index hold, idb included. Phonograms are on by default.

- **Open.** On the Pad, hold `s`. Run `$I open pad`, `$I ui hold-label s 0.8`, `$I ui describe`, `$I shot popup-s`. The dump has a chip labeled `sh` over the held tile, and the page is still `Empty page`.
- **Pick.** Tap the chip. Run `$I ui tap-label sh`, `$I ui describe`. The page reads `sh`, and no `sh` chip remains.
- **No teams.** Hold `b`. Run `$I ui hold-label b 0.8`, `$I ui describe`. No popup, and `b` is typed once.
- **Edge.** Hold a tile at the right end of a row that has teams (`s` in ABC's second row, `p` in QWERTY's first). Run `$I ui hold-label p 0.8` and `$I shot popup-edge` in QWERTY. The teams sit on both sides of the letter's chip, inside the keyboard.
- **Off.** Turn off `Phonograms on long press` in Settings, open the Pad, `$I ui hold-label s 0.8`, `$I ui describe`. No popup; `s` is typed.

## Gotchas

- The real gesture is hold, slide, lift. idb's `--duration` tap holds and lifts in place, which leaves the popup open (lifting on the letter's own chip). Tapping a chip afterwards is the documented second path, not the slide.
- The app's hold is 400ms (`Keys.swift`); the site's Try it keyboard uses 450ms. Hold at least 0.8s here.
- While the popup is open, the held letter has two elements with its label (tile and chip).
- Over the top row the popup stops at the keyboard's top edge; it never draws above the keyboard.
