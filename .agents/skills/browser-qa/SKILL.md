---
name: browser-qa
description: "Tests an app in the browser at phone, tablet and desktop widths, with touch emulation and a throttled 3G connection, fixes what looks broken or feels off, and keeps a before and after screenshot of every fix. Use when asked to QA, test on mobile, check responsiveness, or try an app on a slow connection."
argument-hint: "[pages, flow or URL to test]"
---

# Browser QA

Karel's request, word for word: test this in the browser at different widths, with touch emulation, and on a throttled 3G connection. Fix anything that looks broken or feels off. Save a before and after screenshot for every fix and send a summary afterwards.

This skill fixes what "different widths" and "3G" mean, so two runs on the same app can be compared, and lists what "feels off" means on a phone and on a slow line. Reviewing a design against written guidelines is `web-design-guidelines` (where the `vercel-react` pack is on). An unattended run across the whole product is `/afk`, which Karel starts himself.

## The matrix

| Width | Stands for | Input |
| --- | --- | --- |
| 320 | Small phones, and any phone with large text | touch |
| 375, 390 | Most phones | touch |
| 768 | Tablet portrait, large phone landscape | touch |
| 1024 | Tablet landscape, small laptop | touch |
| 1280, 1440 | Laptops and desktops | mouse |

Touch means a touch screen, a coarse pointer and no hover, so `(hover: hover)` styles do not apply and nothing can be hovered to reveal it. Phone widths render at a device scale of 2, as a real phone does.

3G is the Chrome DevTools "3G" preset (562.5 ms latency, 1.44 Mbps down, 675 kbps up) with a cold cache and the CPU slowed 4x, because a slow network usually comes with a slow phone. `--network slow-3g` (2 s latency, 400 kbps) is for a page that must work on the worst connection, such as a sign-up or a checkout.

The widths stay fixed because a fix checked at one width breaks another. The throttled pass loads each page at the narrowest and the widest width, and records what a visitor sees at 1, 2, 4 and 8 seconds.

## The script

[capture.mjs](scripts/capture.mjs) runs the matrix with Playwright and writes screenshots and `report.json`. Run it from the skill directory with the repo's own Playwright, or the one the environment has installed.

```sh
node <skill>/scripts/capture.mjs --base http://localhost:3000 --paths / /pricing /sign-in --out .qa/<date>/scan --label scan
```

Per page and width it flags sideways scrolling and the element that causes it, tap targets under 44 by 44 px, inputs under 16 px (iOS zooms the page when one gets focus), `:hover` rules with no `(hover: hover)` guard, fixed or sticky elements that cover a quarter of the screen, images without dimensions, layout shift, console errors and failed requests. On 3G it records first and largest paint, load time, requests and bytes.

A flag is a lead, not a finding. Open the screenshot before calling it broken: a 40 px icon button inside a 48 px row is fine. And the script cannot feel anything, so it does not replace using the app.

For a state behind an interaction, such as an open menu or a filled form, write a steps module and clip to the element:

```js
// steps.mjs
export default async (page, { touch }) => {
  await page.getByRole("button", { name: "Menu" }).tap();
};
```

```sh
node <skill>/scripts/capture.mjs --base http://localhost:3000 --paths / --widths 375 --steps steps.mjs --selector nav --out .qa/<date>/03-menu --label before
```

Chromium's touch emulation is not iOS Safari. Where Playwright's WebKit is installed, run the phone widths again with `--browser webkit`. Where it isn't, say so in the summary.

## Rules

- Secret values never go through you. Start the app with the repo's own dev command (with `varlock run` where the repo uses Varlock). Never run `vercel env pull`, `infisical secrets`, `infisical export` or `op read`, and never open a `.env` file. When the app cannot start without secrets, test a preview deployment instead, or stop and say what is missing.
- Test against a local server or a preview deployment, never production with a real account. Sign in only with a test account the repo documents. Submit forms only where the submission goes nowhere real, because 3G retries and double taps are the bugs you are looking for, and on production they create real orders and real emails.
- Fix only what is broken or feels off. A different layout, new copy, removed content or a new component is a design decision. Put it in the summary with a screenshot and let Karel choose.
- Match the repository. Use its tokens, breakpoints and components, and invent no new color, spacing value or breakpoint. When the repo's breakpoints differ from the matrix, fix at the repo's breakpoints and keep testing at the matrix widths.
- Do not touch guarded paths (`.devkit/guarded-paths.txt`). A fix that needs one goes in the summary.
- Fix at most ten things in one run, and keep each fix small, so the pull request stays reviewable. The rest goes in the summary, worst first.

## Steps

1. **Ticket and branch.** Follow the `tickets` skill for one ENG ticket and the `git-flow` skill for the branch. When the working tree holds uncommitted work, use a separate `git worktree` and leave that work as it was. Add `.qa/` to `.git/info/exclude`, so screenshots never reach a commit.
2. **Pick the pages.** Take them from the request. With none named, test the pages people land on (the home page and the top pages in analytics, where analytics is connected) and the flows that make money or keep people: sign-up, sign-in, checkout, and the app's main task. Write the list in `.qa/<date>/notes.md`. Done when every page has a reason to be on the list.
3. **Scan.** Start the app and run the script over the list. Then use each page yourself at 375 and 1280 with touch on at 375: open every menu, dialog and form, scroll the long pages, and go back and forward. Repeat the main flow on 3G, tapping each button once and waiting, then tapping it twice fast. Use [checklist.md](references/checklist.md) for what to look for. Done when every page has been used, not only screenshotted, at both widths.
4. **List the findings.** In the notes, one line per finding: page, widths, what a person sees, how bad it is (broken, feels off, nit) and its likely cause in the code. Group findings with one cause into one. Done when every flag in `report.json` is a finding or is set aside with a reason.
5. **Fix, one at a time.** For each finding, worst first:
   1. Capture **before** with the script, at the widths where it shows and with the steps that reach the state, into `.qa/<date>/<nn>-<slug>/` with `--label before`.
   2. Fix it in the code.
   3. Capture **after** with the same flags and `--label after`. The two must differ only by the fix, so they share the page, width, state and network.
   4. Run the script over the same page at every width, because a fix at 375 can break 1280. Treat any new flag as a regression of this fix.
   5. Run the project's checks and the tests that cover the change (the `verify-before-pr` skill). Commit it alone as a Conventional Commit, so Karel can drop one fix without the others.
   Done when every fix is committed with a before and an after, or dropped with its reason.
6. **Prove the whole branch.** Rerun the scan over the full page list and compare the flags with the first scan. Every flag that remains should be a finding you chose not to fix. Done when the branch passes every check CI runs, or the summary names the ones that couldn't run.
7. **Open the pull request.** Follow the `open-pr` skill: one draft pull request with the `needs-human` label and auto-merge off, because every fix changes what people see. The summary below is its body. Attach each before and after pair to the screenshot table under the opening line with `gh pr create/edit --attach`, as `verify-before-pr` describes, including what to do from a cloud session.
8. **Send the summary.** Post one short message where Karel asked (the thread, or the chat) with the counts, the worst thing fixed, anything that needs him and the pull request link. Where the session can hand files over, such as a project files folder, attach the screenshot pairs there too.

## The summary

The pull request body follows the template. The opening line says in one sentence what got better and where. Below the Summary table, Details holds:

1. **Tested.** Pages, widths, browsers, the network profile, and the test account if one was used.
2. **Fixed.** One entry per commit: what a person saw before, what they see now, the widths it showed at, and the before and after pair. Give numbers for anything measured, such as LCP on 3G before and after.
3. **Not fixed.** Findings left alone, worst first, each with its screenshot and why: a design decision, a guarded path, over the cap, or too large for a small fix.
4. **Not tested.** Real devices, iOS Safari when WebKit wasn't run, pages behind a sign-in the run had no account for, and anything that wouldn't load.

Keep it short enough to read in two minutes. A reader should know from the Fixed list alone what changed on their phone.

## Before you finish

| Pattern | Fix |
| --- | --- |
| A fix has no before or no after | Capture the missing one with the same flags, or check out the parent commit to recreate the before |
| Before and after differ in width, state or scroll | Capture both again with the same flags |
| A fix was checked only at the width it targeted | Rerun the script over that page at every width |
| A commit holds two fixes | Split it, one fix per commit |
| A finding is "looks a bit off" | Say what a person sees and what they expect instead |
| The summary lists commit subjects | Say what a person sees now |
| A flag in `report.json` was neither fixed nor explained | Fix it or add it to Not fixed with the reason |
| The pull request lacks `needs-human` or has auto-merge on | Add the label and turn auto-merge off |
| WebKit or a real device was not used | Name it under Not tested |
| A screenshot was committed | Remove it from the commit; screenshots belong in `.qa/` and the pull request body |
