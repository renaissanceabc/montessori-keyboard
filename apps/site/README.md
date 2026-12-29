# montessorikeyboard.com

Montessori Keyboard's website: a static Next.js site (`output: "export"`), so `next build` writes plain HTML to `out/` that any host can serve. It follows the layout of Galley's site: a sidebar of pages and one column of text, with the product drawn in code. It asks no other host for anything: the fonts, and the keyboards drawn on its phones, are all served by the site.

```bash
bun run --cwd apps/site dev        # http://localhost:3020
bun run --cwd apps/site build      # static HTML in out/
bun run --cwd apps/site typecheck  # next typegen, then bun check
bun run --cwd apps/site test       # bun test: the sitemap and the keyboard's data
```

| Path                              | What it is                                                                                                                                                       |
| --------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `site.config.ts`                  | The domain, the App Store link and whether it's live, GitHub, Renaissance, the support email                                                                     |
| `lib/nav.ts`                      | Every page with its title, description and sections, in sidebar order; the footer's pages                                                                        |
| `lib/meta.ts`                     | Each page's metadata, from the nav                                                                                                                               |
| `lib/keyboard.ts`                 | The rows (QWERTY and ABC), vowels, phonograms, word families and bead-stair colors, as the app has them                                                          |
| `lib/fonts.ts`                    | Allo (trimmed from the `allo-font` package into `fonts/allo-site.woff2` by `bun run site-font`) and Playwrite US Trad (`@fontsource`), through `next/font/local` |
| `components/sidebar.tsx`          | The wordmark and the pages; the page you're on lists its sections and marks the one you're reading                                                               |
| `components/demos/`               | The phones: `tray.tsx` draws the keyboard at true iOS points (the app's Keys.swift geometry), `scenes.tsx` the scenes, `demos.css` the app's palette             |
| `components/stageshow/`           | The parts of Stageshow (MIT, Benji Taylor) the scenes use: the stage, its script and cursor, the phone                                                           |
| `components/stage-figure.tsx`     | Overview's figure: the scenes one after another, with tabs                                                                                                       |
| `app/`                            | One folder per page: Overview (`page.tsx`), `install`, `features`, `privacy`, `faq`, `terms`, `credits`                                                          |
| `app/globals.css`                 | Every style, with the palette as tokens on `:root` (maple) and in the dark-mode block (walnut)                                                                   |
| `app/robots.ts`, `app/sitemap.ts` | robots.txt and sitemap.xml, built from the nav                                                                                                                   |
| `vercel.json`                     | Security headers (a CSP that allows only this site), caching for the icons, the old `/guide` redirect, and the ignore step                                       |
| `scripts/ignore-build.sh`         | Vercel's Ignored Build Step: skips verified non-site previews (see below)                                                                                        |

The icons (`app/icon.png`, `app/apple-icon.png`, `app/favicon.ico`) come from `scripts/icons.py` (`bun run icons`); Next picks the files up by name. The trimmed Allo (`fonts/allo-site.woff2`) comes from `scripts/site-font.py` (`bun run site-font`), and `test/font.test.ts` checks that it has every character the pages use.

## Deploys

Vercel runs `scripts/ignore-build.sh` before installation. Production, main, staging, release branches and first previews always build. For other previews the script compares the checked-out commit with the branch's [last successful deployment](https://vercel.com/docs/environment-variables/system-environment-variables#vercel_git_previous_sha) (`VERCEL_GIT_PREVIOUS_SHA`). A missing or unrelated commit, an empty diff or a Git error triggers a build.

Only changes confined to the listed iOS sources, tests and metadata, documentation, CI workflows and release metadata skip a preview. Site files, dependencies, shared inputs and unknown paths build by default. Keep the list in sync if the site starts using any of those files. Turbo's task inputs control caching separately.

## Design decisions

- **The product is the picture.** The demos are drawn in code, not screenshots: a phone with the keyboard up, where a finger types, holds a tile for its phonograms, swaps in a rhyme and opens 123. They're built with Stageshow (`components/stageshow`); its rules for framing and motion are in Galley's `.claude/skills/stageshow`. The phone runs off the top of the frame so the crop falls in the note and the keyboard is whole; each scene has a `compact` design for a phone-width column, and shows a still under reduced motion.
- **Galley's layout.** A sticky sidebar of pages (a bar across the top on a phone), one 600px column, sections under a small heading and a hairline.
- **The moveable alphabet's palette.** Maple tiles (`#F8E7C9` to `#F0D8B0`, a `#CDAA78` edge) on the gray panel iOS draws behind a keyboard (`#D2D4DA`), on warm paper (`#FBF8F2`). Vowels `#1650B0`, consonants `#B3141A`. Dark mode is walnut, with sky-blue vowels and coral consonants, the same as the app.
- **Allo** for everything, the font the print tiles use, with its single-storey a, tailed l and serifed I on. Playwrite US Trad only for cursive.
- **Accessible.** Real headings, a skip link, a visible focus ring, and each demo is one image with a description of what it shows. Under `prefers-reduced-motion` the demos hold a still frame and the caret stops blinking.
- **Nothing collected.** No cookies, analytics or third-party requests, matching the app's privacy policy.

To publish the App Store link, set `appStoreUrl` and `appStoreLive: true` in `site.config.ts`.
