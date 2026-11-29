# Verify

Nothing is done until the pixel diff is clean or every difference is explained.

## Build a baseline from the same content

The before and after builds must differ only in fonts, or the diff measures content changes instead.

- Build the before from the commit your branch started from, in a separate worktree (`git worktree add ../site-before <base>`). If the branch has been rebased onto new content, rebuild the before from the new base.
- If content comes from a CMS, an API, or a database, point both builds at the same snapshot or fixtures.
- Serve both production builds on two ports at once, for example `next build && next start -p 4001` and `-p 4002`. Not dev servers.
- `pixel_diff.mjs` freezes the clock, seeds `Math.random`, disables animations, transitions, and the caret, scrolls the page to trigger lazy loading, and waits for network idle and `document.fonts.ready` before each screenshot. Anything else that changes between loads (rotating testimonials, live counts, ads) needs a fixture or a mask. A page that differs from itself across two before-only runs cannot be diffed until it is fixed: run `--before` and `--after` against the same server once to prove the page is stable.

## Pages

At least: a page with code, a page with italics and bold italics, a page with accented characters, a page whose components set their own font settings (a pricing table with `tabular-nums`, a hero with a one-off weight), a page with CJK, and the home page. Add any page the scan found with an unusual weight, feature, or side effect.

```sh
node <skill>/scripts/pixel_diff.mjs --before http://localhost:4001 --after http://localhost:4002 \
  --paths paths.txt --out font-diff --viewports 390x844,1280x800 --dpr 1,2
```

It prints `same` or `DIFF` per page, viewport, and scale, with the changed pixel count, the largest channel difference, and the number of regions. For every difference it writes `before`, `after`, and `diff` PNGs and up to six `regionN.png` crops (before, after, and diff side by side). Look at every crop.

## Explain every difference

Each changed region is one of three things. Write down which, with the crop.

- **Content change.** The before and after builds rendered different text or data. Fix the baseline and rerun. A content change is never an acceptable explanation in the final report.
- **Regression to fix.** Glyphs, spacing, weight, or line breaks changed. Common causes: a character left out (it draws in a fallback font; check the platform fonts in the scan), a feature dropped that the site uses (numbers stop lining up, a ligature splits), a weight or axis range too narrow (bold looks synthesized), kerning lost across the core and extended split (subset.md), the extended file behind a fallback face, or changed vertical metrics (every line moves). Fix it and rerun. If the fix costs bytes, say how many.
- **Harmless sub-pixel rounding.** Only anti-aliasing at glyph edges changed, nothing moved by a whole pixel, the page size is the same, and `subset_fonts.py` reported outlines within tolerance. Limiting an axis causes this. Show one crop zoomed in, and give the bytes the axis limit saves, because the full range is identical.

If a difference does not fit, it is a regression until you can show otherwise.

## Re-measure

Run the scan against the after build with the manifest:

```sh
node <skill>/scripts/collect_usage.mjs --base http://localhost:4002 --paths paths.txt --out font-usage-after \
  --manifest public/fonts/manifest.json
```

It prints the bytes per page, warns about double fetches and unused preloads, and checks that each extended file loaded exactly on the pages that contain one of its characters. A page that loads an extended file without needing it, or needs one and did not load it, is a bug. The usual causes are a character in the core that is missing from its `unicode-range`, or a non-ASCII character on that page that you expected in the core.

Also compare the "drawn by" lines between the before and after scans. A family that gains a system font in the after scan is drawing some characters in a fallback.
