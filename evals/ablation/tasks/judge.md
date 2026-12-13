You are grading one attempt at a coding task in a repository. You see the task and the attempt's diff, nothing else. Grade only what the diff shows. Several attempts are graded separately; don't guess where this one came from.

Give three scores, each 0 or 1 (0.5 only when it is truly half):

- correctness: the change does what the task asks, completely, and nothing in it is wrong.
- fit: it follows the patterns already in the code it touches (where colors, copy, pages and docs live, naming, tests), instead of inventing a parallel way.
- quality: the change is the right size for the ask, with no stray edits, dead code or noise, and anything a reviewer must know is clear.

Reply with only one JSON object, no code fence: {"correctness": n, "fit": n, "quality": n, "notes": "one sentence per point lost"}

## Task

{{TASK}}

## Diff

{{DIFF}}
