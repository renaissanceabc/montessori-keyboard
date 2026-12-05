# Grown-ups gate

After setup, the app opens on a gate: a three-digit number spelled out in words (no zeros), typed on a bead keypad, or Face ID, Touch ID or the passcode. The right number opens Settings; a wrong one shakes and gives a new number. The gate comes back whenever the app goes to the background.

## Sub-features

- `gate-show` shows the gate on every launch after setup.
- `gate-unlock` opens Settings for the right number.
- `gate-wrong` shakes, clears and offers a new number for a wrong one.
- `gate-delete` removes the last digit typed.
- `gate-relock` locks again after the app goes to the background.
- `gate-biometry` unlocks with Face ID or Touch ID when the device has it.

## How to get to it (user POV)

- Open the app after finishing setup once.
- Leave the app and come back.

## Driving it with ios.sh

Preconditions:

- Baseline preconditions from the index hold, idb included.
- Setup finished once, by tapping through it (`$I open-flow`, then each screen's button) or, as a precondition shortcut only, `$I open-flow -- -onboarded YES`.

- **Show.** Run `$I open-flow -- -onboarded YES`, `$I ui describe`, `$I shot gate`. The dump has `Grown-ups only`, a number in words (such as `four hundred twenty-seven`), keys `0` to `9`, `Delete`, and `Nothing typed`.
- **Wrong.** Type a number that is not the one shown. Run three `$I ui tap-label <digit>` with a wrong digit first, then `$I ui describe` after a second. The boxes read `Nothing typed` again and the words changed.
- **Delete.** Run `$I ui tap-label 1`, `$I ui tap-label Delete`, `$I ui describe`. Back to `Nothing typed`.
- **Unlock.** Read the words from the dump, turn them into digits, and tap them: `$I ui tap-label 4`, `$I ui tap-label 2`, `$I ui tap-label 7`, `$I ui describe`, `$I shot unlocked`. Settings shows (title `Settings`, the `Open a blank pad` button).
- **Relock.** Send the app to the background and back: `xcrun simctl launch "$SIM" com.apple.Preferences`, then `xcrun simctl launch "$SIM" com.renaissance.montessorikeyboard` (with `eval "$($I env)"` first), `$I ui describe`. The gate is back.
- **Biometry.** `xcrun simctl` cannot enroll Face ID; use Simulator's Features › Face ID › Enrolled, then Matching Face, by hand, and say so in the report.

## Gotchas

- The number is random per showing, so a recipe cannot hard-code digits. Read it from the dump each time.
- `-screen gate` shows the gate with an unlock that does nothing: good for a screenshot, useless for the unlock journey.
- `$I open-flow` relaunches the app, which is itself a fresh launch, so it always shows the gate after setup.
- Relaunching with `-onboarded YES` sets the flag only for that launch's arguments domain; it does not prove setup saves `onboarded`. Finish setup by taps once to prove that.
