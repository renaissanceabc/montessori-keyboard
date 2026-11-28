# Measure the current state

These numbers are the "before" column of the report. Take them before you change anything, from a production build, not a dev server. Dev servers often serve fonts differently.

## Find the fonts

List every web font the site loads and where it is declared:

- `@font-face` rules in global stylesheets, CSS modules, and CSS-in-JS.
- Framework loaders: `next/font/local`, `next/font/google`, `@fontsource/*` imports, Astro or Nuxt font modules, Tailwind `fontFamily` config.
- `<link rel="preload" as="font">` tags in layouts and document templates, and framework options that emit them (`preload: true` in next/font).
- Third-party hosts: Google Fonts, Adobe Fonts, Bunny. Those files are not in the repo. Say so, because subsetting them means self-hosting, which Karel has to approve.

For each family note the files, the `font-style` and `font-weight` descriptors, `font-display`, any `unicode-range` already there, and the fallback stack and any generated fallback face. You will copy the descriptors verbatim into the config, and you must not change the fallbacks.

## Each font file

```sh
uv run <skill>/scripts/inspect_fonts.py --json font-before.json path/to/fonts/*.woff2
```

It reports, per file: bytes and format, glyph count, codepoints by Unicode block, variable axes with min, default, and max, named instances, GSUB and GPOS feature tags, hinting (TrueType instructions, `fpgm`, `prep`, `cvt`, `hdmx`, `VDMX`, `gasp`, CFF hints), vertical metrics, and any OFL Reserved Font Name.

Keep `font-before.json` out of the commit unless it is small. Copy the numbers into the report.

## Each page

Pick the pages first. Include at least: the home page, a long article or doc page, a page with code, a page with italics and bold italics, a page with accented characters, a page with components that set their own fonts or font settings, and a page with CJK if the site has any. Add the pages with the most traffic if you can tell. Write the paths one per line in `paths.txt`.

```sh
node <skill>/scripts/collect_usage.mjs --base http://localhost:3000 --paths paths.txt --out font-usage-before
```

From the output, record per page and viewport: the number of font requests, the font bytes (transfer size, headers included), and what the page preloads. It also warns about a font fetched twice (a preload whose `crossorigin` or URL does not match the `@font-face` rule) and a preload the page never uses. Report those, but fixing them changes loading behavior, so ask before you do.

The same scan is step 3's input, so you do not need to run it twice.
