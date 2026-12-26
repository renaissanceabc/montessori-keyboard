# Invariants

The rules the keyboard and app rely on but did not state, and how each one is now held. Audited at `600c059` on develop (ENG-2574).

Of 26 invariants, 8 were false and are now fixed, 3 are held only by convention, and 15 are proved or checked over their whole domain. The two that hurt children most: a slow press on a letter with no phonograms typed nothing, and holding `i`, `o` or `p` near the right edge typed a phonogram after the slightest wobble.

## How they are checked

| Check                                                                                                                                               | Where                                                             | Runs                                                |
| :-------------------------------------------------------------------------------------------------------------------------------------------------- | :---------------------------------------------------------------- | :-------------------------------------------------- |
| Z3 proofs of the layout math, over every real width from 320 to 1400pt                                                                              | `apps/ios/Proofs/layout.py`                                       | `uv run --with z3-solver apps/ios/Proofs/layout.py` |
| Exhaustive model check of a key press, before and after the fix                                                                                     | `apps/ios/Proofs/press.py`                                        | `python3 apps/ios/Proofs/press.py`                  |
| Finite tables checked over every value: letters, phonograms, sounds, families, numbers, settings                                                    | `apps/ios/Tests/CoreTests/InvariantTests.swift`                   | `bun run ios:test`, and the `iOS` workflow          |
| The popup for every letter at every point of width; `KeyboardModel` through every run of 3 steps (25 kinds) and of 4 core steps, about 105,000 runs | `apps/ios/Tests/KeyboardTests` (`PopupLayoutTests`, `ModelTests`) | same                                                |
| Key rows at random widths (from the property-test work, ENG-2569)                                                                                   | `apps/ios/Tests/CoreTests/KeyRowsTests.swift`                     | same                                                |
| The site's copy of rows, phonograms, families, mark names and bead colors against the Swift                                                         | `apps/site/test/parity.test.ts`                                   | `bun run test`, and CI                              |

The proofs model `RowLayout.spans`, `KeyboardRows` and `PopupLayout` in exact arithmetic. If either changes, change `layout.py` with it; the Swift tests check the same claims on the real code in floating point.

## Summary

| #        | Invariant                                                               | Status                           |
| :------- | :---------------------------------------------------------------------- | :------------------------------- |
| 1        | A press that ends types something                                       | **Broken, fixed**                |
| 2        | The held letter's chip is the one under the finger                      | **Broken, fixed**                |
| 3        | A picked Word mat letter belongs to the word before the cursor          | **Broken, fixed**                |
| 4        | A rhyme offered rhymes with the word typed                              | **Broken, fixed**                |
| 5        | The popup is open only while phonograms are on, over the current layout | **Broken, fixed**                |
| 6        | The app knows whether Full Access is on                                 | **Broken, fixed** (reported)     |
| 7        | The site draws the same rows as the app                                 | **Broken, fixed**                |
| 8        | The site finds rhymes the way the app does                              | **Broken, fixed**                |
| 9        | The strip is as tall as `KeyboardView.height` assumes                   | Was convention, now one constant |
| 10       | A delete tap isn't cancelled by its own release                         | Held by SwiftUI's event order    |
| 11       | The keyboard can read the settings without Full Access                  | Held by iOS, check on device     |
| 12 to 26 | Layout, tables, numbers, settings, model state                          | Proved or checked exhaustively   |

## The five that were broken

### 1. A press that ends types something (High)

**Relied on:** `KeyButton` (Keys.swift) starts a 400ms hold timer on every letter while Phonograms is on (the default). When it fired it marked the press held and called `KeyboardModel.hold`. On lift, a held key hands the lift to the popup instead of typing.

**Broke:** `hold` opens nothing for the letters with no teams (b, f, h, j, l, m, r, v, x, y, z), but the press stayed held, so the lift went to a popup that wasn't there. A child who presses `b` for half a second gets nothing. `press.py` finds it in three events: down, timer, end.

**Fix:** `hold` returns whether it opened, and `KeyButton` marks the press held only when it did. `press.py` shows every finished press now types or lifts into an open popup, for a letter with teams, one without, and delete.

### 2. The held letter's chip is the one under the finger (High)

**Relied on:** `PopupLayout` centers the letter's chip over the held key and runs the teams to its right, and `choice(at:)` picks the chip nearest the finger. Lifting with no slide types the letter only if the finger never moves.

**Broke:** near the right edge the popup can't run right, so it clamps left and the letter's chip ends up far from the key. On a 375pt iPhone in QWERTY, holding `o` puts its chip at x = 45 while the finger is at x = 316, over `oi`. Any wobble of the finger, which a child's finger always has, selects `oi`, and lifting types it. It happens for `i` and `o` in ABC and `i`, `o` and `p` in QWERTY, on most iPhone widths. Z3 finds a counterexample for every popup size from 2 to 8 choices.

**Fix:** the letter takes the slot nearest the held key and the teams fill the other slots in order. Z3 proves the letter's chip is then nearest the key and overlaps its center, for every width and every key. This is visible: near the right edge, some teams sit to the left of the letter, as in Apple's accent picker.

### 3. A picked Word mat letter belongs to the word before the cursor (Medium)

**Relied on:** `tap(letter:)` replaces the letter at `selectedLetter` in whatever word is before the cursor. `refresh()` only dropped the pick when the index ran past the word's end.

**Broke:** pick the `a` in "cat", then move the cursor to "dog": the next letter typed replaced the `o`. Switch the strip to Rhymes or Quiet while a letter is picked (in Settings, or in the app between two showings of the keyboard): the pick is invisible but the next letter still replaces one. `select(letterAt:)` also accepted a pick with the Word mat hidden.

**Fix:** the pick remembers its word and lets go when the word before the cursor changes; leaving Word mat lets go; `select` needs Word mat on.

### 4. A rhyme offered rhymes with the word typed (Medium)

**Relied on:** `WordFamilies.family(of:)` takes any word that ends in a family's two letters.

**Broke:** "boat", "eat", "great", "seat" and "coat" were offered bat, cat and hat; "robin" and "cabin" were offered bin and fin.

**Fix:** the ending must follow only consonants, as a family word does: c-at, ch-at, fl-at. "at" itself still finds its family. "what", "put", "shall" and a few more are spelled like family words but don't rhyme, so a short `unlike` list gives them none. Endings that say different sounds in different words (cow and snow, eat and great, cash and wash) are in a second table, `listed`, where only the words written there belong. Boat, eat and seat now rhyme in their own families.

### 5. The popup is open only while phonograms are on, over the current layout (Low)

**Broke:** in the Settings preview, a popup left open (lifted away from its choices) stayed open after Phonograms was turned off, and stayed over the old key when the order changed.

**Fix:** changing settings closes the popup when phonograms go off or the order changes.

## Open, held by convention, or fixed later

6. **The app knows whether Full Access is on.** The keyboard wrote `fullAccessSeen = true` when it ran with Full Access and never wrote false, because without Full Access it can't write the shared container. Karel turned Full Access off on a device and the app kept saying "Full Access on", relaunch included. It can't be held: iOS tells only the keyboard. Now the keyboard reports each time it shows: a time in the App Group with Full Access, a Darwin notification with or without. The app goes by the latest of: shown with, shown without, or a trip to Settings from the card (back to unknown). Turning it off in Settings without the app or the keyboard showing still leaves an old "on" until the keyboard next shows while the app runs; Karel then turned it on and wanted the card to notice on return (2026-12-15).
7. **The site draws the same rows as the app.** The app's ABC rows were 9/9/8 and the site's 10/9/7. Karel's design audit settled on 10/9/7 for both, and `parity.test.ts` holds the site's rows to the app's.
8. **The site finds rhymes the way the app does.** Fixed 2026-12-26: the live demo lets a visitor type any word, and `rhymesFor` in `apps/site/lib/keyboard.ts` had five families and no consonant rule, so "great" offered bat. The site now has the whole table and the same search, and `parity.test.ts` holds both to the app.
9. **The keyboard is as tall as the extension's height constraint assumes.** `StripView` hard-coded 44 while `KeyboardView.height` used `stripHeight`; now it uses the constant. An empty strip (nothing to rhyme, or Word mat before typing) also took no room, so the keyboard came out 44pt short and the hosting view centered it, leaving blank panel above and below the keys (ENG-3297). The strip now keeps its height when empty, and KeyboardHeightTests checks the height for every strip mode, empty and filled.
10. **A delete tap isn't cancelled by its own release.** `KeyButton` treats `pressed` going false while still active as a system cancel. That works only because SwiftUI runs `onEnded` before it resets the `@GestureState`. It does today, and every key would fail on device if it didn't.
11. **The keyboard can read the App Group without Full Access.** Settings reach the keyboard only through it. Apple documents the container as read-only without Full Access; it's worth checking once on a device with Full Access off.

## Proved or checked over the whole domain

12. Each key order holds a to z once, in three rows of at most ten. (InvariantTests)
13. A letter tile is the same width in every row, both orders. (Z3, KeyRowsTests)
14. Delete sits in the same place and width on letters and 123. (Z3, KeyRowsTests)
15. The last letter row and the bottom row, with or without the globe, meet both edges of the keyboard. (Z3, KeyRowsTests)
16. Every key in the last row is wider than 20pt; the popup stays inside the keyboard for every key and 2 to 8 choices. (Z3)
17. Every phonogram starts with its tile's letter, appears once, and has a sound; the sound table has nothing nobody can type; capital teams are the same teams. (InvariantTests)
18. `Character(label(for:))` never traps: every letter capitalizes to one character. (InvariantTests)
19. Every family word is in one family and finds it again, so a swap stays in the family; rhymes never include the word and fill three slots when the family has four words or more. (InvariantTests, ModelTests)
20. Deleting `deleteCount` characters removes exactly the trailing word and its spaces, over all 3,906 strings of up to five characters from letters, space, full stop and new line. (InvariantTests)
21. `NumberWords.spell` is one to one on 0 to 999 and writes no digits, so the gate has one answer; challenges are 111 to 999 with no zero; no 123 key reaches `spell` outside its range. (InvariantTests)
22. Only 1 to 9 have bead colors. (InvariantTests)
23. All 576 combinations of settings survive the trip to the keyboard, and any mix of missing or garbled keys keeps the rest; a new setting with no line in the lenient decoder fails the test. (InvariantTests)
24. Through every short run of keys, holds, strip taps, settings changes and cursor moves: shift is on only with capitals; the popup is open only with phonograms on, on letters, for a letter with teams; its choice is in range; the strip's word is the word before the cursor; a tap types its label; a swap leaves exactly the rhyme, its capital and its spaces. (ModelTests)
25. The site's rows, phonograms, word families, mark names and bead colors match the app's. (parity.test.ts)
26. Only the app writes the shared container; the keyboard only reads it. (Read from the code: `SettingsStore.save` has one caller, `AppModel`.)
