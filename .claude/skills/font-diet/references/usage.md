# Find what the site uses

The cut is only safe if this list is complete. A missing character falls back to another font. A missing weight is synthesized. A missing feature silently stops applying. Collect from the rendered pages, then read the source for what rendering does not show.

## The page scan

`collect_usage.mjs` (run in measure.md) writes `usage.json` and one text file per family and style, such as `inter-normal.txt` and `inter-italic.txt`, holding every character that style draws on any scanned page. It records:

- **Characters** from every text node, including open shadow roots, `::before`, `::after`, and `::marker` content, `<q>` quotes, input values, and placeholders. `text-transform` is applied first, so uppercase headings record the uppercase letters, and `ß` records `SS`.
- **Weights, styles, and stretch** as computed. That covers `bolder`, `<strong>` inside `<em>`, and one-off overrides in inline styles.
- **Sizes**, which is the optical size the browser asks for when `font-optical-sizing` is `auto` (the default) and the font has an `opsz` axis. It flags when optical sizing is off.
- **`font-variation-settings`, `font-feature-settings`, and every `font-variant-*` value** in use.
- **Side effects that draw glyphs the content does not contain.** `hyphens: auto` draws U+2010 when the font has it, and U+002D otherwise. `text-overflow: ellipsis` draws U+2026. `<q>` and `open-quote` draw curly quotes.
- **Which platform font drew each node.** If CJK shows up as a system font today, it stays that way. The count includes child elements, so a `<code>` inside a paragraph shows up as the monospace font under the paragraph's family.

It also lists the non-ASCII characters that appear on half the scanned pages or more. Those are core candidates.

Scan at a phone and a desktop width (the default), because responsive styles change sizes and sometimes weights.

## What the scan cannot see

Read the source for these and add what you find to the usage:

- **States and interactions**: `:hover`, `:focus`, `:active`, `[aria-expanded]`, `[data-state]` styles that change weight or style; menus, dialogs, toasts, tooltips, and error messages that render only after interaction.
- **Inline component styles**: `style={{ fontWeight: 650 }}`, styled-components, Emotion, CSS modules, Tailwind arbitrary values (`font-[550]`, `[font-variation-settings:...]`), and SVG `font-weight` attributes. Grep for `fontWeight`, `font-weight`, `fontVariationSettings`, `font-variation-settings`, `fontFeatureSettings`, `font-feature-settings`, `font-variant`, `fontStyle`, `font-style`, `italic`, `font-synthesis`, `hyphens`, `text-overflow`.
- **Media and container queries** that change size or weight at widths you did not scan, and `@media print`.
- **Content the scan did not reach**: other locales, CMS content, user content, generated dates and numbers, email templates that share the CSS. The Latin-1 and Latin Extended-A floor below is the safety net for these.
- **Pages behind sign-in.** Scan them with a test account, or say in the report which ones you could not reach.

## Turn the usage into a spec

For each font file, write down:

- **Characters.** Everything the usage lists for that family and style, plus all of Latin-1 (U+00A0-00FF) and Latin Extended-A (U+0100-017F), which stay even if unused. Drop CJK and other scripts that a system font draws today.
- **Core characters.** ASCII (U+0020-007E) plus the punctuation most pages use: curly quotes U+2018-201D, en and em dash U+2013-2014, ellipsis U+2026. Add U+2010 if `hyphens: auto` is in use, and any non-ASCII character the scan finds on most pages, such as a © in the footer or a no-break space. Each one left out makes every page download the extended file.
- **Axis ranges.** For each axis, the min and max of the values in use, clamped to the font's own range. `wght` comes from the computed weights, `opsz` from the font sizes (unless optical sizing is off or `font-variation-settings` sets it), `wdth` from `font-stretch`, and any other axis from `font-variation-settings`. Pin an axis to one value only when nothing overrides it anywhere: no other weight, no inline style, no hover state.
- **Features.** Keep the ones the browser turns on by default (`ccmp`, `locl`, `mark`, `mkmk`, `rlig`, `rvrn`, `calt`, `clig`, `curs`, `dist`, `kern`, `liga`, `rclt`, plus `abvm`, `blwm`, `init`, `medi`, `fina`, `isol` for scripts that need them) unless the site turns one off everywhere. Add every feature the site turns on: each tag in `font-feature-settings`, and the tags behind `font-variant-*` (`tabular-nums` is `tnum`, `oldstyle-nums` is `onum`, `slashed-zero` is `zero`, `diagonal-fractions` is `frac` with `numr` and `dnom`, `small-caps` is `smcp`, `all-small-caps` adds `c2sc`, `discretionary-ligatures` is `dlig`, `super` and `sub` are `sups` and `subs`). Character variants and stylistic sets (`cv01`, `ss02`) only if the site sets them. Drop everything else.
- **Hinting.** Drop it, as asked. Note in the report if Windows is in scope.
- **Synthesis.** If a style or weight is synthesized today (no italic file, a weight outside the file's range), keep it synthesized. Do not add files.
