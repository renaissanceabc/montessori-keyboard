# Pad

The Pad is a blank page with the full keyboard under it, for writing without opening another app. A grown-up opens it from the pen button in Settings' bar; `Clear` empties the page. It uses the settings chosen in Settings.

## Sub-features

- `pad-open` opens from Settings' pen button.
- `pad-type` types on the page with the full keyboard, strip included.
- `pad-clear` empties the page; `Clear` is disabled on an empty page.
- `pad-settings` follows the current settings.

## How to get to it (user POV)

- Pass the gate, then tap the pen button (`Open a blank pad`) at the top right of Settings.

## Driving it with ios.sh

Preconditions:

- Baseline preconditions from the index hold, idb included.
- Settings reached through the gate (`grown-ups-gate.md`), or `$I open settings` for a look without the gate.

- **Open.** From Settings, run `$I ui tap-label "Open a blank pad"`, `$I ui describe`, `$I shot pad-empty`. The title is `Pad`, the page reads `Empty page`, and `Clear` is disabled.
- **Type.** Run `$I ui tap-label c`, `$I ui tap-label a`, `$I ui tap-label t`, `$I ui describe`, `$I shot pad-cat`. The page reads `cat` and the strip offers rhymes.
- **Clear.** Run `$I ui tap-label Clear`, `$I ui describe`. The page reads `Empty page` again.
- **Settings.** Change Order to QWERTY in Settings, go back to the Pad, and `$I shot pad-qwerty`. The tiles are in QWERTY order.
- **Seeded look.** `$I open pad "The cat sat"` is CI's Pad screenshot: for comparing a pull request's before and after, not for proving typing.

## Gotchas

- The Pad is not the extension: it proves the shared `KeyboardView`, not that the extension loads or reads the App Group. Use `typing.md`'s extension journey for that.
- The caret blinks unless Reduce Motion is on, so two screenshots of the same state can differ by the caret.
