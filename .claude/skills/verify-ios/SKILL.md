---
name: verify-ios
description: "DRAFT, never executed: launch the Montessori Keyboard iOS app and its keyboard in a run-owned simulator, drive the Pad, Settings and the grown-ups gate, and capture screenshots. Use on a Mac with Xcode 26 to prove an apps/ios change the way a child or grown-up would see it, after proving this skill itself once."
---

# Verify the iOS app (DRAFT)

> **DRAFT. This skill has never been executed.** It was written on Linux, where there is no Xcode or simulator, from the repo's own commands: `apps/ios/package.json` (`ios:generate`, `ios:build`, `ios:test`), `.github/workflows/ios.yml` (simulator pick, `simctl` install, launch and screenshots), `apps/ios/Project.swift` (bundle ids, schemes) and `Sources/App/DebugScreens.swift` (`-screen`, `-padText`). Before anyone relies on it, run it end to end once on a Mac per `/create-verification-skill` step 4 (launch, doctor, one mapped feature, evidence, stop, evidence still there), fix what fails, and delete this banner. Until then treat every step as a hypothesis. The list of unproven assumptions is at the bottom.

In a cloud session there is no simulator: open a pull request that touches `apps/ios` and read its `iOS` workflow run (build, unit tests, and light and dark screenshots of every debug screen in the `screenshots` artifact). The site has its own skill, `verify-site`.

```sh
I=.claude/skills/verify-ios/scripts/ios.sh   # or .cursor/skills/verify-ios/scripts/ios.sh
```

## Launch

Prerequisites: macOS with Xcode 26 (CI pins 26.6), `mise install` at the repo root (Tuist 4.205 and SwiftLint from `mise.toml`), and `bun install`. Taps need [idb](https://fbidb.io): `brew install facebook/fb/idb-companion` and `pipx install fb-idb`. Without idb the skill still builds, launches and screenshots every screen.

```sh
$I launch                          # tuist generate, xcodebuild for the simulator into apps/ios/build, new simulator, install
$I launch --device "<iPad name>"   # another device type, named as `xcrun simctl list devicetypes` lists it
$I launch --no-build               # reuse apps/ios/build
```

Launch builds the way CI does (`xcodebuild build -workspace MontessoriKeyboard.xcworkspace -scheme MontessoriKeyboard -destination 'generic/platform=iOS Simulator' -derivedDataPath build CODE_SIGNING_ALLOWED=NO`; the simulator needs no signing), creates a simulator named `verify-ios-<run id>` on the newest iOS runtime, boots it (`simctl bootstatus -b`), sets the status bar to 9:41, installs the app with its keyboard extension, and opens Simulator on it. Ready is `READY sim=<udid> device="iPhone 17" run=<run id> evidence=/tmp/verify-ios/evidence/<run id>`. A cold build takes several minutes.

Isolation: each run makes its own simulator, so a simulator someone is using is never driven, erased or shut down. One run per checkout; state is in `/tmp/verify-ios/state/<checkout key>/`. A fresh simulator also means a fresh app: not onboarded, default settings, keyboard not added.

## Doctor

```sh
$I doctor
```

Read-only: the run simulator exists and is booted, `com.renaissance.montessorikeyboard` is installed, the keyboard extension `com.renaissance.montessorikeyboard.keyboard` came with it, `apps/ios` has not changed since launch (WARN: stop and launch again), and whether idb is there for taps.

## Drive

Three ways in, from cheapest to most real:

1. **Debug screens.** Debug builds open one screen from a launch argument (`DebugScreens.swift`): `welcome setup choose tryit gate settings pad strip numbers guide about`, and `-padText` seeds the Pad. `$I open pad "the cat"` relaunches straight onto the Pad with that text. This is how CI takes its screenshots. It skips the gate and onboarding, so it proves how a screen looks, not how a grown-up reaches it.
2. **The app's own flow.** `$I open-flow` relaunches with no `-screen`: setup on a fresh install, the grown-ups gate after it. `$I open-flow -- -onboarded YES` starts at the gate by setting `onboarded` in the launch arguments' defaults domain, which `AppModel` reads with `UserDefaults.standard.bool(forKey: "onboarded")`. That is a precondition shortcut, not the thing under test.
3. **Taps (idb).** `$I ui describe` dumps the accessibility tree (and saves it as evidence). `$I ui tap-label "s"` taps the element labeled `s`; `$I ui hold-label "s" 0.8` holds it 0.8s for the phonogram popup; `$I ui tap <x> <y>` taps a point.

Stable handles are VoiceOver labels from the source: letter tiles are labeled with their letter; `Shift`, `Delete`, `Space`, `Return`, `Numbers` (the 123 key; `Letters` on the 123 layer), `Next keyboard`; digit keys `1` to `0`; popup chips their team (`sh`); rhyme chips their word, the strip `Rhymes with <family>`; the Pad's page reads `Empty page` or its text; Settings' pen button `Open a blank pad`; the gate's keys `0` to `9`, `Delete`, and its boxes `Nothing typed` or `Typed 1 2`. The Settings preview keyboard repeats every key label, so on Settings a label is ambiguous; drive the Pad for typing.

`$I look dark` and `$I look light` switch the simulator's appearance (maple and walnut).

## Evidence

Everything goes to `/tmp/verify-ios/evidence/<run id>/`: `$I shot <name>` writes `<name>.png` from the simulator, and `$I ui describe` writes `ui-<time>.json`, the accessibility tree, which is the text proof (what the Pad page says, which choice is selected).

- Drive the real path: tap the tiles on the Pad, unlock the gate by typing its number. Do not seed state that the feature under test produces: `-padText` is for a starting line, never for the result of typing.
- Capture before and after: a `shot` and a `ui describe` before the tap that matters and after it.
- Check side effects: a setting changed in Settings must show in the Pad (and in the extension) after the change; the gate must lock again after the app goes to the background (`xcrun simctl launch` of another app, or the home button).
- No network to watch: the app makes no requests. If a journey needs to prove that, run it with Console.app or `log stream --predicate 'process == "MontessoriKeyboard"'` and say what was watched.
- For a pull request, `AGENTS.md` wants before and after screenshots and a short video for motion: `xcrun simctl io <sim> recordVideo /tmp/verify-ios/evidence/<run id>/<name>.mp4` (Ctrl-C to stop).

## Cleanup

```sh
$I stop
```

Shuts down and deletes the run simulator by its UDID (never `simctl shutdown all`, never another simulator), and removes the run state. The evidence folder stays and `stop` prints its file count. `apps/ios/build` is gitignored build output and stays for the next `--no-build`.

## Helpers

`scripts/ios.sh` (executable): `launch`, `doctor`, `open <screen> [padText] [-- args]`, `open-flow [-- args]`, `shot <name>`, `look light|dark`, `ui describe|tap|tap-label|hold-label|text`, `env`, `stop`. `eval "$($I env)"` sets `SIM`, `RUN_ID` and `EVIDENCE`.

## Feature map

[`features/README.md`](features/README.md) indexes one file per feature a child or grown-up uses. Keep it honest with `/maintain-verification-skill` (Karel starts it) once this skill is proven.

## Unverified in this draft

Everything below was written from source and docs, not observed:

- `ios.sh` has passed `bash -n` only. It has never run on macOS's bash 3.2.
- `simctl list runtimes -j` exposing `platform` and `version` keys as `newest_runtime` reads them, and `simctl create` taking the device type by name ("iPhone 17").
- `simctl listapps` listing the extension's bundle id, which doctor uses.
- idb's `describe-all` JSON shape (`AXLabel`, `frame.x/y/width/height`) and `ui tap --duration` as a long press that SwiftUI's hold (400ms in `Keys.swift`) accepts.
- That a `-onboarded YES` launch argument reaches `UserDefaults.standard` and opens the gate.
- That the Pad's keyboard and the debug screens draw the same as in CI's screenshots on a locally created simulator.
- The extension journey in `features/typing.md`: adding the keyboard in the simulator's Settings and switching to it with the globe key by taps.
