# Cut and split

## Where things live in the repo

- `scripts/fonts/subset_fonts.py`, copied from this skill. It is the script Karel reruns.
- `scripts/fonts/fonts.config.json`, the spec from usage.md.
- `scripts/fonts/source/`, the original font files, unchanged. Move them here if the site served them directly, and keep the old URLs out of the CSS.
- `scripts/fonts/usage/*.txt`, the character lists from the scan, so a rerun keeps the same characters.
- The generated `*.woff2`, `manifest.json`, and CSS, wherever the site serves fonts from (`public/fonts/`, `static/fonts/`). All committed.
- `scripts/fonts/README.md`: the rerun command, when to rerun (below), and what the config means.

Use `uv run scripts/fonts/subset_fonts.py scripts/fonts/fonts.config.json`. The script declares its dependencies inline, so `uv` needs no setup. Without `uv`, `pip install fonttools brotli` in a virtualenv. Do not add a Python dependency to the project. If the repo has a `package.json`, a `"fonts:subset"` script that runs that command is fine. Do not call it from `build`.

## The config

Paths are relative to the config file.

```json
{
  "out_dir": "../../public/fonts",
  "url_prefix": "/fonts/",
  "css_out": "../../src/styles/fonts.generated.css",
  "fonts": [
    {
      "id": "inter",
      "src": "source/InterVariable.woff2",
      "css": { "font-family": "Inter", "font-style": "normal", "font-weight": "100 900", "font-display": "swap" },
      "axes": { "wght": [400, 700], "opsz": [16, 32] },
      "features": ["ccmp", "locl", "mark", "mkmk", "rlig", "rvrn", "calt", "clig", "curs", "dist", "kern", "liga", "rclt", "tnum"],
      "hinting": false,
      "core": { "unicodes": ["U+0020-007E", "U+2010", "U+2013-2014", "U+2018-201D", "U+2026"] },
      "extended": { "unicodes": ["U+00A0-017F"], "text_files": ["usage/inter-normal.txt"] },
      "check_axis_values": { "wght": [500, 600] }
    }
  ]
}
```

- `css` is copied verbatim into each generated `@font-face`. Copy it from the current rule, `font-display` included. The script rewrites only `font-weight`, to the limited `wght` range.
- `axes`: `[min, max]` limits a range, a single number pins the axis, and a missing axis stays as it is.
- `check_axis_values`: weights and sizes in use between the ends, so the outline check covers them too.
- `rename`: `{ "Reserved Name": "New Name" }`. Required when the font has an OFL Reserved Font Name. The script refuses to run without it, and refuses a new name that still contains the reserved one. Pick a neutral name, such as the project's name for the font. It changes the internal family and PostScript names only; the copyright notice keeps the reserved name, and CSS still uses the `font-family` from `css`.
- `outline_tolerance_units`: defaults to 1/1000 of the em. Leave it.

The extended file gets every requested character the source has that the core does not. Each file's `unicode-range` is built from the characters the output file actually maps, not from what was requested, so a range never claims a character the file cannot draw. The script prints the requested characters the source lacks. Those fall back today and keep falling back.

## Run it and read what it says

The script exits 1 and prints `PROBLEM` lines when a kept glyph's outline or advance differs from the source beyond the tolerance at any checked axis location, when a character went missing, or when vertical metrics changed. Fix each one. Do not raise the tolerance to make them go away. Then run `inspect_fonts.py` on the outputs and check:

- Each file's axes are the ranges you asked for, and its features are what you kept (a feature with no lookups left on the kept glyphs disappears, which is fine).
- No hinting remains.
- The renamed family and PostScript names no longer contain any Reserved Font Name.
- The core is small. A core over about 30 KB usually means a non-ASCII-heavy core or an axis you could have limited.

Run it twice. The output must be byte-identical, so a rerun with nothing changed leaves `git status` clean. The script fixes the timestamp that would otherwise change. If the outputs still differ, find out why before you commit.

## Wire it into the site

- Replace the old `@font-face` rules with the generated ones, or import the generated CSS where the old rules were. Keep the order of the rest of the stylesheet.
- The core and extended files of one style are two `@font-face` rules with the same `font-family`, `font-style`, and `font-weight`. Never give the extended file its own family name. If a generated fallback face (such as next/font's `"Inter Fallback"`) sits between two families in the stack, the fallback draws the extended characters and the real font never does.
- Preload the core of each style the first screen uses, with the same URL and `crossorigin` as its `@font-face`, or the browser fetches it twice. Preload what the site preloads today, mapped to the new core files, and nothing more. Never preload an extended file.
- next/font: `next/font/local` cannot give two files of one family different `unicode-range` values (its `src` entries take a path, weight, and style). Leave next/font and its fallback face for that family as they are and stop, or move that family to hand-written `@font-face` rules only if you can keep the same fallback face and preload, and say which in the report. next/font/google already subsets by script on Google's side; moving off it is a change of host, so ask.

## Characters that cross the core and extended split

Chrome shapes each face's characters as a separate run, so kerning and contextual substitutions between a core character and an extended character are lost. "Café" shifts after the "f", and "Vá" loses its kerning. Duplicating the core characters into the extended file does not help, because the browser still picks the core face for them.

The pixel diff on the accented page shows this. When it does, the default is to keep the rendering: move the extended characters that appear in the scanned content into the core, rerun, and diff again. Report the bytes this adds to every page, next to the alternative (keep them extended, save those bytes, and accept the kerning change on pages that use them), so Karel can choose.

## When it needs rerunning

Write this list into the README next to the script:

- A source font is replaced or upgraded.
- The site starts using a weight, style, size, axis value, or OpenType feature outside what the config keeps. A weight outside the range gets synthesized, a size outside the `opsz` range clamps, and a feature that was dropped stops applying.
- Content adds characters the fonts have but the subsets dropped, such as a new language. Those draw in a fallback font. Rerun the scan and compare its character files with the committed ones.
- A non-ASCII character starts appearing on most pages, which makes every page download the extended file.

`subset_fonts.py --check` exits 1 when a source font, the config, a usage file, or the script changed since the last run. It cannot see new content or styles. Only a fresh scan does.
