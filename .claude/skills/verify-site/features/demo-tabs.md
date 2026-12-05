# Demo tabs

Overview opens with a phone that plays the keyboard by itself: a finger types, holds a tile for its phonograms, swaps in a rhyme and opens 123. The scenes hand on to each other in a loop, the tabs beneath jump to one, the caption names what it shows, and a pause button stops the motion. With reduced motion the phone holds a still and there is no pause button.

## Sub-features

- `demo-autoplay` plays the scenes in order, Type, Phonograms, Rhymes, Numbers, and around again.
- `demo-tab` jumps to the scene whose tab is chosen and updates the caption.
- `demo-pause` stops and restarts the motion.
- `demo-still` shows a still with no pause button under reduced motion.

## How to get to it (user POV)

- Open Overview (`/`); the phone is the first thing under the lede.
- Choose `Type`, `Phonograms`, `Rhymes` or `Numbers` under the phone.
- Choose `Pause the animation` at the phone's top right.

## Driving it with site.sh

Preconditions:

- Baseline preconditions from the index hold.

- **Tab.** Choose Numbers. Run `$S drive --name demo-tab -- 'goto /' 'scope role=group[name="Show"]' 'expect-attr button Type aria-pressed true' 'click button Numbers' 'expect-attr button Numbers aria-pressed true' 'scope' 'expect-text "bead stair"' 'shot numbers'`. The Numbers tab is pressed and the caption reads "On 123 each digit carries its beads in the bead stair’s colors."
- **Autoplay.** Wait on Type. Run `$S drive --name demo-autoplay -- 'goto /' 'scope role=group[name="Show"]' 'expect-attr button Type aria-pressed true' 'wait 9000' 'expect-attr button Phonograms aria-pressed true' 'scope' 'expect-text "Hold a tile"'`. The Type scene ends and Phonograms is pressed without a click.
- **Pause.** Pause the phone. Run `$S drive --name demo-pause -- 'goto /' 'scope css=figure.fig' 'click button "Pause the animation"' 'expect-attr button "Pause the animation" aria-pressed true' 'shot paused' 'click button "Pause the animation"' 'expect-attr button "Pause the animation" aria-pressed false'`. The button reads pressed and the phone shows its still.
- **Still.** Reduce motion. Run `$S drive --name demo-still --reduced-motion -- 'goto /' 'scope css=figure.fig' 'expect-none button "Pause the animation"' 'expect img "A phone with Montessori Keyboard: a finger types “a cat sat” on wooden tiles, blue vowels and red consonants."' 'shot still'`. No pause button, and the phone shows its finished still.

## Gotchas

- The scenes advance by themselves. Assert a tab's `aria-pressed` right after choosing it; a long wait in the same drive will see the next scene.
- Overview has three demos with a `Pause the animation` button each (the phone, On iPad, Companion app). Scope to `css=figure.fig` for this one.
- `Numbers` and `Phonograms` also name links in the sidebar on Features and the 123 key in Try it. Scope to `role=group[name="Show"]`.
- The autoplay timing depends on the scene scripts. If `demo-autoplay` fails on timing alone, read the Type scene's script before calling it a regression.
- The phone is one image to a screen reader (`role=img` with a description). Its tiles are not buttons; drive Try it for typing.
