/**
 * Pull request rules the ENG-3271 ablation found agents break without the prose that used to
 * state them: the title names its ENG ticket (12 of 18 runs missed it), and the body keeps the
 * template's What and Risk rows (10 of 18 dropped them). Policy already checks the closing line.
 * The `PR rules` workflow runs it; locally, set the variables and run it.
 *
 *   TITLE=… BODY=… HEAD_REF=… BASE_REF=… AUTHOR=… bun scripts/pr-rules.ts
 */

export type PullRequest = {
  title: string;
  body: string;
  headRef: string;
  baseRef: string;
  author: string;
};

/** The same pull requests Policy exempts: bots, release-please and promotions carry no ticket. */
export function exempt(pr: PullRequest): boolean {
  if (["dependabot[bot]", "release-please[bot]", "ren-releaser[bot]"].includes(pr.author)) {
    return true;
  }
  if (pr.headRef.startsWith("release-please--") || pr.headRef.startsWith("dependabot/")) {
    return true;
  }
  return (
    (pr.headRef === "develop" && pr.baseRef === "staging") ||
    (pr.headRef === "staging" && pr.baseRef === "main") ||
    (pr.headRef === "develop" && pr.baseRef === "main")
  );
}

/** Each rule the pull request breaks, with how to fix it. */
export function problems(pr: PullRequest): string[] {
  if (exempt(pr)) return [];
  const found: string[] = [];
  if (!/\bENG-\d+\b/.test(pr.title)) {
    found.push(
      "The title names no ticket: add its ENG id, as in `fix(keyboard): keep the ring green (ENG-1234)`.",
    );
  }
  for (const row of ["What", "Risk"]) {
    const line = pr.body.split("\n").find((l) => l.includes(`**${row}**`));
    const cell = line?.split("|")[2]?.trim() ?? "";
    if (!line) {
      found.push(
        `The body has no **${row}** row: keep the Details table from .github/pull_request_template.md.`,
      );
    } else if (cell === "") {
      found.push(`The body's **${row}** row is empty: fill it in.`);
    }
  }
  return found;
}

if (import.meta.main) {
  const env = process.env;
  const found = problems({
    title: env.TITLE ?? "",
    body: env.BODY ?? "",
    headRef: env.HEAD_REF ?? "",
    baseRef: env.BASE_REF ?? "",
    author: env.AUTHOR ?? "",
  });
  for (const problem of found) console.error(problem);
  if (found.length > 0) process.exit(1);
  console.log("PR rules: ok");
}
