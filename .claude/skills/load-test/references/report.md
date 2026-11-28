# Report

Karel should see, in one look, which queries break at scale, which you fixed, and how sure you are.

## What the suite leaves in the repo

- The seeder, the runner, and a README with the one command that runs it all, such as `bun run loadtest`. The README states the 1x assumptions, the budget, and what was capped.
- `loadtest/report/summary.json`, `report.md`, and `chart.svg` from the last full run, and the same for a second metric such as documents read when you recorded one. Commit these.
- The engine evidence (plans, read patterns, documents read) for every query that degrades or breaks, before and after.
- Raw `.jsonl` samples only when they are small (under about 1 MB). Otherwise gitignore them and keep the summary.

The suite does not run in CI by default. It is slow and needs a database. Add a manual workflow only if Karel asks.

## The chart

`analyze.mjs` draws one panel per query: median latency on a log scale against data scale on a log scale, with 95% intervals, before as a dashed line, after as a solid line, the budget as a dotted line, and an × where samples failed. A flat line is a query that scales. A line climbing at 45 degrees grows with the data.

Attach it to the pull request body with `gh pr create/edit --attach`. If `--attach` refuses SVG, render it to PNG first, for example with Playwright: load the SVG with `page.setContent`, then `page.screenshot({ fullPage: true })`.

## Pull request body

Lead with the verdict in one or two sentences: how many queries were tested, how many broke or degraded before, how many are fixed, and what is left.

Then:

- What "Check the database first" found: each store, its engine and version, and which hot paths use it.
- The chart.
- The summary table from `report.md`: before and after median at 1000x, growth before and after, speedup with its interval, the Holm-corrected p, and the verdicts.
- Per fix, one line: the query (`file:line`), the cause from the engine's evidence, the change, and its number at 1000x. For example: "`lifemap.list` whale: seq scan on `timeline_items.lifemap_id`. Added an index. Median 2.0 s → 4.5 ms at 1000x, 442x faster [404x, 493x], p < 0.001, 40 samples per side."
- What is not fixed and why, with its ticket.
- How it was measured: the engine and its version, where it ran (Docker, local deployment, emulator), machine, sample counts, the budget, and anything capped. Link the full `report.md` for every cell.

Call a result inconclusive when the interval includes 1 or the p is over 0.05. Do not round it into a win.
