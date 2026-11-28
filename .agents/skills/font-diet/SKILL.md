---
name: font-diet
description: Make a site's web fonts load faster without changing how anything looks. Subset each font to the characters, axes, and features the site uses, split it into a preloaded core and an extended file behind unicode-range, and prove it with before and after pixel diffs. Use when asked to optimize, subset, shrink, or speed up web fonts, or to cut font bytes per page.
---

# Font diet

Shrink font bytes as far as they go while every page renders exactly as it does today. Measure first, find what the site really uses, cut each font down to that, split it into a small preloaded core and an extended file that loads only when a page needs it, and prove nothing moved with pixel diffs.

The result is a script Karel runs by hand, its committed output, a note on when to rerun it, and a report with bytes per font and per page and the diff results.

## Rules

- Rendering stays identical. Any visual change is a regression unless Karel approves it. If an optimization would change rendering, do not ship it by default: tell Karel what it saves, in bytes, and what it changes, with a crop, and keep the site looking the same.
- Keep the current loading behavior. Do not touch `font-display`, the fallback font stack, or generated fallback faces (`size-adjust` and metric overrides).
- No font processing in the build. Write a script that is run by hand, commit what it writes, and document when it needs rerunning. Do not add it to `build`, `postinstall`, or CI.
- Keep the original font files in the repo, so the script can be rerun from them.
- Leave CJK, emoji, and any other script the fonts do not cover today to the system fonts that draw them today.
- Font tools have quirks. Check every generated file. Do not trust a subset because the tool exited 0.

## Scripts

The skill ships four. Copy `subset_fonts.py` into the repo (for example `scripts/fonts/`), because it is the committed script Karel reruns. Run the others from the skill directory.

| Script | Does | Needs |
| --- | --- | --- |
| [inspect_fonts.py](scripts/inspect_fonts.py) | Size, glyph count, coverage by block, variable axes, OpenType features, hinting, vertical metrics, and OFL Reserved Font Names of each file | `uv run` (inline deps), or `pip install fonttools brotli` |
| [collect_usage.mjs](scripts/collect_usage.mjs) | Per page: characters per font family and style after `text-transform`, weights, sizes, variation and feature settings, side effects, which platform font drew the text, font requests and bytes, preloads | `playwright` |
| [subset_fonts.py](scripts/subset_fonts.py) | From a JSON config: limits axes, subsets, drops hinting and unused features, renames Reserved Font Names, writes core and extended WOFF2 files, `@font-face` CSS with exact `unicode-range`, and `manifest.json`. Checks every kept glyph's outline and advance against the source. `--check` says whether a rerun is due | fonttools, brotli |
| [pixel_diff.mjs](scripts/pixel_diff.mjs) | Screenshots each page from a before and an after server at several viewports and scales, diffs them, and writes diff images, crops of each changed region, and `report.json` | `playwright` |

## Steps

Read each reference when you reach its step, not before.

1. **Ticket.** Follow the `tickets` skill. One ticket covers the measurement, the script, its output, and the report.
2. **Measure the current state.** Read [measure.md](references/measure.md). Record each font file's bytes, glyph count, axes, features, and hinting, and each page's font bytes and preloads. These are the before numbers.
3. **Find what the site uses.** Read [usage.md](references/usage.md). Run the page scan, then read the styles for what a scan cannot see: inline component styles, hover and focus states, one-off weight overrides, bold inside italics, and side effects such as `hyphens: auto`.
4. **Cut and split.** Read [subset.md](references/subset.md). Write the config, run `subset_fonts.py`, wire the generated `@font-face` rules and the core preload into the site, and fix every problem the script reports.
5. **Verify.** Read [verify.md](references/verify.md). Build a baseline from the same content, pixel-diff before and after, and explain every difference. Re-measure bytes per page and confirm the extended files load only where needed.
6. **Report.** Read [report.md](references/report.md). It goes in the pull request body and in the reply to Karel.

## Known traps

These were reproduced in Chromium while this skill was written. Each one changes rendering, so each one is checked in verify.md.

- **Text runs split at the face boundary.** Chrome shapes each `@font-face` file's characters as a separate run. Kerning and contextual features between a core character and an extended character are lost, so "Café" moves after "f". Putting the core characters into the extended file as well does not help. The fix is to move such characters into the core, which costs bytes. subset.md says how to choose.
- **A fallback face between the two files.** Core and extended must be two `@font-face` rules of the same family name. If the extended file sits behind another family in the stack, such as a generated `"Inter Fallback"`, the fallback draws the extended characters first and the real font never does.
- **Axis limits round outlines.** Limiting a variable axis re-encodes the deltas in whole font units, so outlines and advances move by a unit or two. That shows as sub-pixel anti-aliasing differences on every page. It is the one difference Karel classes as harmless sub-pixel rounding, but report what it saves, because the full axis range is pixel-identical.
- **OFL Reserved Font Names.** A subset is a modified version under the OFL. A font with a Reserved Font Name must be renamed internally. The CSS family name does not change, so rendering does not either.

## Asking Karel

Ask once, at the start, only what the repo cannot tell you: which pages matter most, whether Windows rendering is in scope (dropping hinting can change small text on Windows, which macOS ignores and the Linux screenshots may not show), and whether the fonts may move from a third-party host to self-hosted files if they are not self-hosted today. If nobody answers, keep the current host, test the pages the scan finds, and say so in the report.

## Pull request

Follow `open-pr`. Title it like `perf(fonts): subset and split web fonts (ENG-xxxx)`. Put the report in the body with the before and after numbers and the diff results. Add `needs-human` and leave auto-merge off when any rendering difference remains, or when you deviated from the brief. Otherwise the usual auto-merge rules apply.

## Later

Two follow-ups are worth offering once this lands, not doing now: inline the core font in the global stylesheet as a data URL, so it arrives with the CSS, and precache the extended files after the page is idle.
