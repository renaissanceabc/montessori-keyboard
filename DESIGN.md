# Design

The look and feel decisions Karel made that a check holds, and why. The values themselves live in the code: colors in `Palette` (`apps/ios/Sources/UI/Theme.swift`) and the site's CSS tokens, bead colors in `BeadStair` (`apps/ios/Sources/Core/Beads.swift`), sizes next to the views that use them.

- Vowels are blue and consonants red, "y" included in red, as in the classroom box (`LettersTests`).
- Every key order has three rows of at most ten, and turning capitals off leaves shift's slot empty, so switching order or capitals moves no key (`InvariantTests`, `KeyRowsTests`).
- Allo everywhere, with its learner forms baked into Allo Learner by `scripts/learner-fonts.py` (lint rule `allo`).
- The icon is maple only: one icon for light and dark mode (`scripts/repo-rules.ts`).
