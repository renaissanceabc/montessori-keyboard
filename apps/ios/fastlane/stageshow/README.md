# App Store screenshots

The six screenshots in `../screenshots/en-US` are built here with [Stageshow](../../../../.claude/skills/stageshow/SKILL.md): a caption in Allo Learner Bold over a real simulator capture, in the kit's iPhone or an iPad built the same way, on a maple ground. Colors are `Palette`'s maple page and ink (`Theme.swift`), with the ground fading to a deeper maple.

- `index.tsx`: the scene, one Stageshow example for all six (`?shot=iphone-pad`, `ipad-settings` and so on).
- `shot.css`: the ground, caption, device shadow and the iPad frame.
- `export.mjs`: renders each one at the store's exact size as a JPEG with no alpha channel (iPhone 6.9" 1320 × 2868 at 3x, iPad 13" 2064 × 2752 at 2x).
- `assets/` (gitignored): the captures and the font, made by the steps below.

## Remake them

1. Build the app for the simulator (`bun run ios:build`) and install it on an **iPhone 18 Pro** (its screen is the kit Phone's, 402 × 874) and an **iPad Pro 13-inch (M5)**, both in light mode. On the iPad, set Settings › Multitasking & Gestures to Full Screen Apps, or the window's resize handle shows in the corner. Set the iPad's status bar to 9:41 (`xcrun simctl status_bar <udid> override --time "9:41" --batteryState charged --batteryLevel 100`); the iPhone's is the Phone's own.
2. Launch each Debug screen and take a full-resolution screenshot into `assets/` as `<device>-<screen>.png` (`iphone-pad.png`, `ipad-welcome.png`…): `-screen pad -padText "a cat sat on a mat.⏎a fox hid in a box.⏎a hen sat in a pen"` (real line breaks, so the strip shows the rhymes for "pen"), `-screen welcome`, `-screen settings`. Copy `apps/ios/Sources/Shared/Fonts/AlloLearner-Bold.otf` into `assets/` too.
3. Clone Stageshow at the commit the rendev copy pins (`.claude/skills/stageshow/SKILL.md`), copy this folder into it as `examples/mk-appstore`, and start its preview on port 5199:

   ```sh
   cd /tmp/stageshow/stageshow
   npx vite playground --config playground/vite.config.ts --port 5199
   node examples/mk-appstore/export.mjs <repo>/apps/ios/fastlane/screenshots/en-US
   ```

## Rehearsal

- **Started from** `phone-touch` (a phone app, whole kit Phone on a tinted ground), stilled.
- **Changed:** the Phone's own status bar and island over the capture (the capture's status bar is covered with the screen's own surface, `Palette.page` or `paper`); one gutter on the sides and the foot; the caption sized to clear both edges; the iPad drawn as the kit's pro band round black glass, since the kit has no iPad.
- **Deliberate:** each device is whole, not bled off the bottom as Stageshow's framing prefers. The Pad's keyboard runs to the foot of the screen, and a bled set would cut its bottom row; the three in a set keep one layout. `film.mjs` reports `framing: whole but off center` (the caption takes the top) and `empty pane` (it can't see a capture painted as the screen's background); both are expected.
- **Not checked:** dark mode (the store shows one set, and it's maple), other locales.
