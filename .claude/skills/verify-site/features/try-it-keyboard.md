# Try it keyboard

Overview's "Try it" section has a working copy of the keyboard: a visitor taps tiles to type into a two-line note, holds a tile for its letter teams, taps a rhyme to swap the last word, opens 123 for digits in bead-stair colors, and switches between ABC and QWERTY order and print and cursive letters underneath.

## Sub-features

- `live-type` types a letter, space, shift for one capital, delete, and return into the note.
- `live-phonogram` holds a tile with letter teams for 450ms to open its popup, and types the team picked.
- `live-no-teams` holds a tile with no teams, which types its letter when released.
- `live-rhyme` offers three rhymes for the last word and swaps the word for the one tapped.
- `live-numbers` switches to digits with bead colors and back to letters.
- `live-order` switches the tiles between ABC and QWERTY order.
- `live-letters` switches the tiles between print and cursive.

## How to get to it (user POV)

- Open Overview (`/`) and scroll to the "Try it" heading. It starts with `we went to the farm` on the first line and `the cat` on the second.
- Click or tap the tiles with a mouse, or touch them on a phone.
- Choose `ABC` or `QWERTY` and `Print` or `Cursive` under the keyboard.

## Driving it with site.sh

Preconditions:

- Baseline preconditions from the index hold.
- The note shows its starting text: every drive opens a fresh page, so it always does.

- **Type.** Tap `t`, space and `a`. Run `$S drive --name live-type -- 'goto /' 'scope css=.mk-live' 'click button t' 'click button Space' 'click button a' 'expect-text "the catt a"' 'click button Delete' 'expect-text "the catt "' 'click button Shift' 'click button b' 'click button c' 'expect-text "the catt Bc"' 'shot typed' 'click button Return' 'aria after-return'`. The live region reads `Typed so far: we went to the farm the catt Bc` before return; only the next letter after shift is a capital; after return `the catt Bc` is the first line and the second is empty.
- **Phonogram.** Hold `s`. Run `$S drive --name live-phonogram -- 'goto /' 'scope css=.mk-live' 'hold button s' 'expect button "s h"' 'shot popup' 'aria popup' 'click button "s h"' 'expect-text "the catsh"' 'expect-none button "s h"' 'shot picked'`. The popup shows `s` and `sh` over the held tile, the hold itself types nothing, and picking `sh` types it and closes the popup.
- **No teams.** Hold `b`. Run `$S drive --name live-no-teams -- 'goto /' 'scope css=.mk-live' 'hold button b' 'expect-text "the catb"'`. No popup opens and `b` is typed once.
- **Rhyme.** Tap a rhyme. Run `$S drive --name live-rhyme -- 'goto /' 'scope role=group[name="Rhymes"]' 'aria strip' 'click button "h a t"' 'scope css=.mk-live' 'expect-text "the hat"' 'scope role=group[name="Rhymes"]' 'expect button "c a t"' 'shot swapped'`. The strip offers `bat`, `hat` and `mat` for `cat`; after the tap the note reads `the hat` and the strip offers `cat` among the rhymes.
- **Numbers.** Tap 123. Run `$S drive --name live-numbers -- 'goto /' 'scope css=.mk-live' 'click button Numbers' 'expect button Letters' 'click button 3' 'expect-text "the cat3"' 'shot numbers' 'aria numbers' 'click button Letters' 'expect button a'`. Digits 1 to 0 and the marks replace the letters, each digit tile carries its beads (visible only in the screenshot), and `Letters` brings the tiles back.
- **Order.** Choose QWERTY. Run `$S drive --name live-order -- 'goto /' 'scope role=group[name="Order"]' 'expect-attr button ABC aria-pressed true' 'click button QWERTY' 'expect-attr button QWERTY aria-pressed true' 'scope css=.mk-live' 'aria qwerty' 'shot qwerty'`. The snapshot lists the letter tiles from `q`, `w`, `e` instead of `a`, `b`, `c`.
- **Letters.** Choose Cursive. Run `$S drive --name live-letters -- 'goto /' 'scope role=group[name="Letters"]' 'click button Cursive' 'expect-attr button Cursive aria-pressed true' 'scope css=.mk-live' 'shot cursive'`. The tiles redraw in Playwrite US Trad; only the screenshot shows it.
- **Phone.** Repeat any bullet with `--mobile` and `tap` in place of `click`. `hold` works at phone width too.

## Gotchas

- The popup's chips and the rhymes are named letter by letter: `s h`, `h a t`. Plain `sh` or `hat` finds nothing.
- While the popup is open there are two buttons named `s` (the tile and the popup's own chip), so `click button s` fails as ambiguous. Pick from the popup or close it with another key first.
- `Numbers` is also an Overview demo tab. Scope to `css=.mk-live` before `click button Numbers`, or the drive can hit the wrong one.
- `expect-text` matches a substring, so assert the whole changed tail (`the catt a`), not one letter that was already there.
- The line holds 22 characters. Past that, the text moves up to the first line, so a long typing journey must assert the new lines, not the original ones.
- Bead colors and cursive letter shapes are not in the accessibility tree. Prove them with a screenshot and name the file in the report.
- The `hold` step uses the mouse even with `--mobile`. A real long touch is not covered; the iOS keyboard's long press is a separate check in `verify-ios`.
