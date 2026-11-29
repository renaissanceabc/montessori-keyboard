# Report

Karel should see, in one look, how many bytes each font and each page lost, whether anything looks different, and where you did not do what he asked.

## Pull request body and reply

1. **Bytes per font.** One row per source file: before bytes, core bytes, extended bytes, glyphs before and after, axes before and after, features dropped, and hinting dropped.
2. **Bytes per page.** One row per scanned page at the desktop width: font bytes before and after, the files it loads, and whether it loads an extended file and which character triggered it. Add a total for a first visit to the home page.
3. **Pixel diffs.** The pages, viewports, and scales diffed, how many were identical, and one line per remaining difference with its class (regression fixed, or sub-pixel rounding) and a crop. Attach crops with `gh pr create/edit --attach`, or link them if the tool refuses.
4. **Deviations.** Everything you did differently from the brief and what it cost: characters moved into the core and their bytes, an axis left at its full range, a family left on next/font or a third-party host, pages you could not scan, Windows rendering not checked. Say "none" if there are none.
5. **Rerun.** The command, and the list of reasons to rerun from the README.
6. **Later.** One line offering the two follow-ups: inline the core font in the global stylesheet, and precache the extended files after idle.

Keep the scan output, the manifest, and the diff `report.json` numbers consistent with the tables. If you rerun anything, regenerate the tables.

## What stays in the repo

- The script, its config, the source fonts, the usage character files, the generated fonts, manifest, CSS, and the README.
- Not the screenshots, the diff images, or the scan JSON. Put those in the scratchpad or attach them to the pull request.
