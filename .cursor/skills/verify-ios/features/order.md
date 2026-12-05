# Order and letter shapes

A grown-up chooses whether the tiles run in ABC order (the default) or QWERTY, and whether they show print or cursive letters. Setup asks once ("Make it yours"); Settings changes it later, and the keyboard follows the next time it appears.

## Sub-features

- `order-setup` picks ABC or QWERTY and Print or Cursive during setup.
- `order-settings` changes them later in Settings' Keyboard group.
- `order-follows` shows the change on the Pad and in the extension.

## How to get to it (user POV)

- During setup, on "Make it yours": `ABC` or `QWERTY`, `Print` or `Cursive`.
- In Settings, the `Order` and `Letter shapes` rows under Keyboard.

## Driving it with ios.sh

Preconditions:

- Baseline preconditions from the index hold, idb included.

- **Setup.** Run `$I open-flow`, then tap through `Set up keyboard`, `Next` (or `Skip`) to "Make it yours", then `$I ui tap-label QWERTY`, `$I ui tap-label Cursive`, `$I ui describe`, `$I shot choose`. The two choices carry the selected trait in the dump.
- **Follows.** Finish setup to Try it and `Done` (lands on Settings), then `$I ui tap-label "Open a blank pad"`, `$I shot pad-qwerty-cursive`, `$I ui describe`. The Pad's first row starts `q`, `w`, `e` and the screenshot shows cursive tiles.
- **Settings.** From Settings, `$I ui tap-label ABC` and `$I ui tap-label Print`, then open the Pad again and `$I shot pad-abc-print`. The first row is back to `a` to `j`.
- **Debug look.** `$I open choose` and `$I open settings` give screenshots of those screens without the flow, for a pull request's before and after.

## Gotchas

- The segmented rows are drawn by the app, not system controls. Check in `ui describe` how a segment exposes its label and selected state before relying on `tap-label`.
- `ABC` and `QWERTY` appear in both setup and Settings, never on one screen together, so the labels are unique per screen.
- Cursive letters look different only in pixels; the letter labels stay the same. Prove cursive by screenshot.
