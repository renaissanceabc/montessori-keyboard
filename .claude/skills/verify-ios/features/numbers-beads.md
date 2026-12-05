# Numbers and bead colors

The 123 key swaps the letters for digits and punctuation. Each digit carries its quantity in the Montessori bead stair's colors (1 red, 2 green, 3 pink, and so on), or as rods, or plain, as a grown-up chooses. Every numeral sits at the same height, and 0 keeps the empty space where beads would be. The bead colors match the site's (`apps/site/lib/keyboard.ts`).

## Sub-features

- `num-layer` switches to digits and marks and back to letters.
- `num-type` types a digit.
- `num-beads` shows each digit's beads in bead-stair colors (the default).
- `num-style` switches between Beads, Rods and Plain in Settings.

## How to get to it (user POV)

- Tap `123` at the bottom left of the keyboard; `ABC` (labeled `Letters`) goes back.
- Settings › Learning › `Numbers`.

## Driving it with ios.sh

Preconditions:

- Baseline preconditions from the index hold, idb included.

- **Layer.** Run `$I open pad`, `$I ui tap-label Numbers`, `$I ui describe`, `$I shot numbers-beads`. Digits `1` to `0` and a `Letters` key are in the dump; the screenshot shows the bead rows in the stair's colors.
- **Type.** Run `$I ui tap-label 3`, `$I ui describe`. The page reads `3`.
- **Back.** Run `$I ui tap-label Letters`, `$I ui describe`. Letter tiles are back.
- **Style.** Choose Rods, then Plain, in Settings › Numbers; after each, open the Pad, tap `Numbers` and `$I shot numbers-rods` / `$I shot numbers-plain`.
- **Dark.** `$I look dark` and repeat the layer shot; walnut keeps the bead colors readable.
- **Options page.** `$I open numbers` screenshots the Numbers settings page.

## Gotchas

- Bead colors are pixels only. Compare the screenshot against the colors in `Beads.swift`, and say which file you checked.
- On the Settings screen the preview keyboard's 123 key and the `Numbers` row share a label. Drive from the Pad.
