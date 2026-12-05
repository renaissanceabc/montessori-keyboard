# Typing

A child taps wooden tiles to type. Each tap types its letter; space, delete and return do what they say; delete repeats when held. Shift is there only when a grown-up turned on Capitals with shift, and it lasts for one letter. The same keyboard types on the app's Pad and, once added in Settings, in any app.

## Sub-features

- `type-letter` types a lowercase letter per tap.
- `type-space-return` types a space and starts a new line.
- `type-delete` deletes one character per tap, and repeats when held.
- `type-shift` types one capital when Capitals with shift is on; there is no shift tile when it is off.
- `type-extension` types into another app through the keyboard extension.

## How to get to it (user POV)

- Open the app, pass the gate, and tap the pen button (`Open a blank pad`) in Settings' bar.
- In any app with a text field, after adding Montessori Keyboard in Settings › General › Keyboard › Keyboards, tap the globe key to switch to it.

## Driving it with ios.sh

Preconditions:

- Baseline preconditions from the index hold, idb included.

- **Letters.** Open the Pad and tap c, a, t. Run `$I open pad`, `$I ui tap-label c`, `$I ui tap-label a`, `$I ui tap-label t`, `$I ui describe`, `$I shot type-cat`. The page's label reads `cat`.
- **Space and return.** Tap `Space`, then `Return`, then `a`. Run `$I ui tap-label Space`, `$I ui tap-label Return`, `$I ui tap-label a`, `$I ui describe`. The page reads `cat ` and a new line with `a`.
- **Delete.** Tap `Delete` once, then hold it. Run `$I ui tap-label Delete`, `$I ui describe`, then `$I ui hold-label Delete 2`, `$I ui describe`. One tap removes one character; a two-second hold empties the page (`Empty page`), since it repeats after 450ms every 90ms.
- **No shift by default.** Run `$I ui describe` on the Pad. No element is labeled `Shift`, and the tile's place shows bare tray in `$I shot no-shift`.
- **Shift.** Turn on Capitals with shift in Settings (see `grown-ups-gate.md` to get there), then open the Pad from the pen button. Run `$I ui tap-label Shift`, `$I ui tap-label c`, `$I ui tap-label a`, `$I ui describe`. The page reads `Ca`: one capital, then lowercase.
- **Extension.** Add the keyboard and type in another app. In the run simulator open Settings › General › Keyboard › Keyboards › Add New Keyboard and choose Montessori Keyboard (by `$I ui tap-label` on each row), open the app's own Try it screen (`$I open tryit`), tap the text box, tap `Next keyboard` until the tiles show, then `$I ui tap-label c`, `$I ui tap-label a`, `$I ui tap-label t`, `$I shot extension`. The text box shows `cat` typed by the extension.

## Gotchas

- The Settings page pins a preview keyboard with the same labels. Type on the Pad, or every `tap-label c` is ambiguous.
- Without Capitals with shift there is no `Shift` element at all; a missing label is the expected state, not a broken lookup.
- Adding a keyboard in the simulator's Settings is several screens of taps whose labels come from iOS, not this repo, and change between iOS versions. Save a `ui describe` at each screen.
- The simulator's hardware keyboard can hide the software keyboard in a text field. Toggle it off with Simulator's I/O › Keyboard › Connect Hardware Keyboard (Shift-Command-K) before the extension journey.
