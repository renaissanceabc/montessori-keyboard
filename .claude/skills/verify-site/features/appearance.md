# Appearance

The sidebar's appearance switch shows the site in the system's look, or pins maple (light) or walnut (dark). A pinned look is kept in the browser and comes back on the next visit with no flash of the other one, and System follows the operating system again.

## Sub-features

- `look-system` follows the system's light or dark setting, the default.
- `look-pin` pins Light or Dark and redraws the page at once.
- `look-keep` keeps a pinned look across a reload and on other pages.
- `look-unpin` returns to System and follows the system again.

## How to get to it (user POV)

- Choose `System`, `Light` or `Dark`, the three icon buttons at the bottom of the sidebar (at the end of the top bar on a phone).
- Set the operating system to dark mode.

## Driving it with site.sh

Preconditions:

- Baseline preconditions from the index hold.
- Nothing is pinned: every drive starts with empty `localStorage`.

- **System.** Run `$S drive --name look-system --scheme dark -- 'goto /' 'scope role=group[name="Appearance"]' 'expect-attr button System aria-pressed true' 'scope' 'shot system-dark'`. System is pressed and the page is walnut because the browser asks for dark.
- **Pin and keep.** Pin Dark in a light browser. Run `$S drive --name look-keep -- 'goto /features' 'scope role=group[name="Appearance"]' 'click button Dark' 'expect-attr button Dark aria-pressed true' 'scope' 'shot pinned' 'reload' 'scope role=group[name="Appearance"]' 'expect-attr button Dark aria-pressed true' 'scope role=navigation[name="Site"]' 'click link FAQ' 'expect-url /faq' 'scope role=group[name="Appearance"]' 'expect-attr button Dark aria-pressed true' 'scope' 'expect heading FAQ' 'shot faq-still-dark'`. The page turns walnut at once, stays walnut after the reload, and FAQ opens walnut too.
- **Unpin.** Run `$S drive --name look-unpin -- 'goto /' 'scope role=group[name="Appearance"]' 'click button Dark' 'click button System' 'expect-attr button System aria-pressed true' 'reload' 'expect-attr button System aria-pressed true' 'scope' 'shot unpinned'`. Back on System, the light browser shows maple again after a reload.
- **Phone.** Repeat any bullet with `--mobile`. The switch sits at the end of the top bar.

## Gotchas

- Maple versus walnut shows only in the screenshots; the accessibility tree is the same in both. Name the screenshot in the report.
- A drive's browser asks for light unless `--scheme dark` is passed, so `look-system` must pass it to prove anything.
- The pinned look lives in `localStorage` for this browser only, and every drive starts a new browser. Prove `look-keep` inside one drive.
- A `shot` right after a click can catch the old page: assert the new page (`expect-url`, a heading) before the screenshot.
- Do not set `data-theme` or `localStorage` by script: the proof is that the button does it.
