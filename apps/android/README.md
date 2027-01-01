# Montessori Keyboard for Android (prototype)

A native Kotlin input method that draws and types like the iOS keyboard. It is a prototype to see what an Android version would take. Nothing ships from here, and no workflow builds it.

## What works

- ABC and QWERTY tiles, shift with caps lock, delete with repeat, space, return and the 123 layer with bead colors.
- Maple in light mode and walnut in dark, in Allo or cursive, drawn from parts at the same sizes as on iPhone.
- Phonograms on a held tile, and three rhymes above the tiles.
- Space as a trackpad, curly quotes, a return icon that fits the field, and @ or / beside space in email and web fields.
- Key clicks and a light tap under the finger.
- A node for every key, for TalkBack.
- A bare settings page to turn the keyboard on and try it.

The app asks for no permissions at all. Without `INTERNET`, Android itself stops it from sending anything.

## Layout

| Path   | What it is                                                                                                                                      |
| ------ | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| `core` | Plain Kotlin: rows, layout, phonograms, rhymes, palette and the keyboard's state. `ParityTest` checks its tables and colors against the Swift.  |
| `app`  | The input method, its one view, and the settings page. No libraries beyond Android itself. The fonts come from `apps/ios/Sources/Shared/Fonts`. |

## Running it

You need JDK 21 and the Android SDK (platform 36), with `ANDROID_HOME` set. Android Studio brings both.

```sh
cd apps/android
./gradlew test              # both modules; also draws every look into app/build/renders
./gradlew :app:lintDebug
./gradlew :app:installDebug # on a connected phone or emulator
```

Then open the app, turn the keyboard on, and switch to it.

## Where Android differs from iOS

**It allows more:**

- Clicks and haptics need no permission, so there is no Full Access step to explain.
- The app and the keyboard are one process, so a setting changes the open keyboard at once.
- The keyboard can draw above itself. The popup over the top row uses clear room above the strip, so it never covers the held key.
- The whole panel is ours. It is painted the same gray as the iOS panel, but it could be any color.
- It can bundle and play recorded letter sounds.

**It asks for more care:**

- Our keyboard stays up in password fields, where iOS swaps in its own. The strip stays blank there, so it never shows a password back as rhymes.
- Those fields also need capitals and symbols that this keyboard may not have. The way out today is the globe or Android's own keyboard button.
- Screens, navigation bars and phone makers' changes vary far more, so it needs checking on real devices.

## What finishing it would take

1. **Real devices.** Touch feel, speed on a cheap phone, gesture and button navigation, a phone on its side, a tablet and a foldable.
2. **Letter sounds.** Android's speech engines differ by phone and don't promise to read IPA, so a recorded sound for each letter and team is the dependable way.
3. **The rest of the keyboard.** The word mat, number rods, the split layout for foldables and the number row on large tablets.
4. **The companion app.** Welcome, setup, the grown-ups gate, live preview, the pad and the guide, designed as on iOS.
5. **Password fields.** Decide whether they always offer shift and a second page of symbols.
6. **Release.** A Play Console account and listing, the Families policy forms, signing, an adaptive icon, CI, and a way to keep the two apps in step.
