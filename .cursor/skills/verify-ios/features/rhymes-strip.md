# Rhymes strip

Above the tiles, a strip offers three rhymes from the last word's family (cat: bat, hat, mat). Tapping one swaps the last word for it, keeping its capital and the spaces. A grown-up can switch the strip to Word mat (the last word as tiles, to change one letter) or Quiet (hidden).

## Sub-features

- `strip-rhymes` shows three rhymes for a word in a family and none for others (boat, eat).
- `strip-swap` replaces the last word with the rhyme tapped.
- `strip-wordmat` shows the last word as tiles; tap one, then a letter, to replace it.
- `strip-quiet` hides the strip.

## How to get to it (user POV)

- Type a word on the keyboard; the strip sits above the tiles.
- Settings › Learning › `Strip` opens Rhymes, Word mat and Quiet.

## Driving it with ios.sh

Preconditions:

- Baseline preconditions from the index hold, idb included. The strip is Rhymes by default.

- **Rhymes.** Start the Pad with a word and look at the strip. Run `$I open pad "the cat"`, `$I ui describe`, `$I shot strip-cat`. The strip is labeled `Rhymes with at` (or the family the app names) and holds three word chips.
- **Swap.** Tap one. Run `$I ui tap-label hat`, `$I ui describe`. The page reads `the hat`.
- **No family.** Type a word outside the families. Run `$I open pad "the boat"`, `$I ui describe`. No rhyme chips; the strip is blank with no helper text.
- **Word mat.** Choose Word mat in Settings › Strip, open the Pad, type `cat`, `$I ui tap-label c` on the strip's tile, then `$I ui tap-label h` on the keyboard, `$I ui describe`. The page reads `hat`.
- **Quiet.** Choose Quiet, open the Pad, `$I shot strip-quiet`. No strip above the tiles.
- **Options page.** `$I open strip` screenshots the Strip settings page and its previews.

## Gotchas

- `-padText` only seeds the starting line. The swap must be a real tap, and the proof is the page label after it.
- In Word mat, the strip's letter tiles and the keyboard's tiles share labels. Check the dump for how the strip's tiles are labeled before the tap.
- `Numbers` and `Strip` are Settings row labels; `Numbers` is also the 123 key's label on the preview keyboard.
