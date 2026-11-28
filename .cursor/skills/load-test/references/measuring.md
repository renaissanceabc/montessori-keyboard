# Measuring

Time what a user waits on, enough times to tell real changes from noise. The engine reference says how to call the app's code and what evidence the engine gives.

## What to time

- Wall time of the app's call, from the client side: the client call through to the decoded result. That includes the round trip, the engine's work, and decoding.
- Run as the app runs: its role, its auth identity, its session settings. A test that bypasses access rules measures the wrong thing.
- Set a timeout (for example 10 s). A timeout, an error, or a hit engine limit is a sample with `ok: false`, and `ms` set to the time it took. Do not drop it.
- Reads use realistic parameters: a median tenant and the whale, the first page and a deep page (page 50, or the last cursor), and a typical search term.
- Writes start from the same data every sample. Roll back in a transaction where the engine allows it. Otherwise reset from the snapshot between rounds, or write to fresh records and delete them outside the timed region.

## A second metric

Wall time is noisy. Where the engine reports how much work a call did (documents read, rows scanned, buffers read, bytes read), record that too, in the same sample, such as `"docsRead": 1840`. It is close to deterministic and shows growth even when the time is still small. Analyze it with `--metric`.

## Sampling

- Use a warm cache, like production. Run each query a few times before recording, and throw those runs away. If cold reads matter, say so and run a separate cold variant.
- Record at least 30 samples per query, scale, and side. Use 50 or more when the effect is small.
- Run in rounds. In each round, run every query once in a shuffled order. Drift, background work, and the host's noise then spread across all queries instead of landing on one.
- Before and after must be interleaved, not run as two blocks an hour apart:
  - For a query change, keep both versions in the runner and alternate them in the same round, against the same instance.
  - For a schema or index change, keep two instances from the same seed: one at the base schema and one with the fix. Alternate between them in each round.
- Concurrency is an optional dimension. When locks, write conflicts, or the connection pool could matter, also run with N parallel clients, and tag those samples with a `variant` such as `c16`.
- Check the machine before a run: `uptime` and `nproc`. Nothing heavy runs beside it. Write the engine version, the settings you changed, the CPU, and the memory into the results.

## Sample format

One JSON object per line, appended as you go:

```json
{"query":"lifemap.list","variant":"whale","scale":100,"phase":"before","ms":41.7,"ok":true,"docsRead":1840}
```

`query` is a stable name such as the router procedure or the Convex function path. `phase` is `before` or `after`. Put the raw files under the suite's results directory.

## Engine evidence

For each query at each scale and side, save what the engine says about the work: a plan, a scan count, the documents read. The engine reference says how. That evidence explains a number. It is not the number. The timing samples are.

## Analyze

```sh
node .claude/skills/load-test/scripts/analyze.mjs loadtest/results/*.jsonl --out loadtest/report --budget-ms 200
node .claude/skills/load-test/scripts/analyze.mjs loadtest/results/*.jsonl --out loadtest/report-reads --metric docsRead --budget-ms 1000
```

`bun` works too. It writes `summary.json`, `report.md`, and `chart.svg`, and prints the report. It computes:

- Per cell: n, errors, the median with a 95% bootstrap interval, and p95. A failed sample ranks as worse than every success, so failures are never hidden.
- Growth: the slope of log median on log scale. Near 0 is flat (an index lookup). Near 1 grows with the data (a scan). 0.5 or more is flagged.
- Before against after, per query and scale: a two-sided Mann-Whitney U test, Holm-corrected across every comparison, and the speedup (before median over after median) with a 95% bootstrap interval.
- A verdict per query: `ok`, `degrades`, or `breaks`.

With `--metric`, the budget is in that metric's unit, and the speedup is the reduction factor.

A difference is real only when the Holm-corrected p is under 0.05 and the speedup interval does not include 1. A cell with fewer than 30 samples gets a warning. Rerun it.
