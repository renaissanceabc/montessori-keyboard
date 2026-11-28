# Step 6: Identities

Dashboard work, shared across all of Karel's repos. Karel does it, before the preview proof in Step 4. You tell him exactly what to add.

## Two projects per repo, four identities for the org

Infisical Free has no custom roles. The built-in project roles (Admin, Member, Viewer, No Access) apply to every environment in a project, so a Viewer on a project with `prod` can read prod. Environment-scoped permissions and custom roles are paid features. The isolation therefore comes from projects, not roles, and works on every tier:

- **`<repo>`** holds `dev` and `staging`. Vercel Preview and a Vercel `staging` custom environment both read `staging`. There is no `preview` environment (Karel's call): Viewer reads every environment in a project, so a split buys no isolation, only duplicate values.
- **`<repo>-prod`** holds `prod` only.

There are four machine identities for the whole org, reused by every repo. Each gets the built-in **Viewer** role on exactly one of the two projects. A non-prod identity never has a role on any `-prod` project, so it cannot read prod however its token was obtained.

Infisical matches subject, audience, and claims as glob patterns. In its OIDC patterns `*` matches any characters, including `:` and `/`, and `{a,b}` matches either. The patterns list each onboarded repo and Vercel project by name, so a repo that has not been onboarded cannot log in at all.

Karel created these four in the Renaissance org on 2026-11-07. Their IDs are already in the Step 4 header ([runtime-oidc.md](runtime-oidc.md)):

| Identity | ID |
| --- | --- |
| `vercel-prod` | `07371204-f858-4069-a271-9b58533f687c` |
| `vercel-preview` | `7d4a4c33-c8cd-4bbb-b06e-0e12a3111989` |
| `github-prod` | `ad6d0817-678b-4048-9e45-39a362f81b8a` |
| `github-ci` | `1b91fd63-533d-4913-aa05-8acc29fac284` |

| Identity | Issuer and discovery URL | Audience | Subject pattern | Viewer on |
| --- | --- | --- | --- | --- |
| `vercel-prod` | `https://oidc.vercel.com/<team-slug>` | `https://vercel.com/<team-slug>` | `owner:<team-slug>:project:{<p1>,<p2>}:environment:production` | each `<repo>-prod` |
| `vercel-preview` | `https://oidc.vercel.com/<team-slug>` | `https://vercel.com/<team-slug>` | `owner:<team-slug>:project:{<p1>,<p2>}:environment:{preview,staging}` | each `<repo>` |
| `github-ci` | `https://token.actions.githubusercontent.com` | `https://github.com/<owner>` | `repo:<owner>{,@<owner-id>}/{<r1>,<r2>}{,@*}:*` | each `<repo>` |
| `github-prod` | `https://token.actions.githubusercontent.com` | `https://github.com/<owner>` | `repo:<owner>{,@<owner-id>}/{<r1>,<r2>}{,@*}:environment:production` | each `<repo>-prod` |

`<p1>` are Vercel project names and `<r1>` are GitHub repo names.

**Never put one item in braces.** Infisical reads `{production}` as the literal text `{production}`, not as `production`, so no token matches. education-supply's `vercel-prod` subject ended in `environment:{production}`, and every prod build after promotion failed with `403 Access denied: OIDC subject not allowed`. Preview still worked, because `{preview,staging}` has two items. Braces are for two or more names. One name is written bare.

Copy-paste forms, with Renaissance's names filled in. Replace the project and repo lists with the onboarded ones:

```text
vercel-prod     owner:renaissanceabc:project:{education-supply,atrium}:environment:production
vercel-preview  owner:renaissanceabc:project:{education-supply,atrium}:environment:{preview,staging}
github-ci       repo:renaissanceabc{,@203197609}/{education-supply,atrium}{,@*}:*
github-prod     repo:renaissanceabc{,@203197609}/{education-supply,atrium}{,@*}:environment:production
```

With only one repo onboarded, the lists lose their braces: `project:education-supply:environment:production` and `repo:renaissanceabc{,@203197609}/education-supply{,@*}:*`. The `{,@...}` groups keep theirs, because they have two items (empty and the ID).

`migrate.sh doctor` reads all four identities through the Infisical API under Karel's login. It tests each subject against this repo's real subjects with Infisical's glob rules. It also checks that the audience, issuer and project roles match the tables here. It fails on single-item braces, an empty subject or audience, and a subject this repo's tokens would not match. For each failure it prints the corrected pattern to paste. Run it before the preview proof, and again before promotion.

The patterns match names, so keep them in step with the repos. A renamed or transferred repo stops matching, which fails closed: update the pattern. A deleted repo's name must come out of the patterns in the same change, or a new repo created later with that name would match and read the old repo's secrets. Repos created after July 15, 2026 also carry an immutable `@<repo-id>`; for those, Karel can pin it (`<r1>@<repo-id>` in place of `<r1>{,@*}`) with the ID from `gh api repos/<owner>/<repo> --jq .id`.

- `vercel-preview` must not see prod. Preview deploys run any branch's code.
- **Staging.** Many of Karel's repos (not all) have a `staging` custom Vercel environment that deploys a persistent branch, such as education-supply's `develop` to `staging.education.supply`. Its OIDC subject ends in `environment:staging`, so `vercel-preview`'s pattern ends in `environment:{preview,staging}` and staging builds log in too. On a custom environment Vercel sets `VERCEL_ENV=preview`, so `APP_ENV` is `preview`. The header's `remap` sends both `preview` and `staging` to the Infisical `staging` environment, so staging and every other preview read the same values. A repo without a staging environment loses nothing from the wider pattern.
- `github-prod` only issues to jobs running in a GitHub `production` environment. That environment is the only gate in front of prod in CI, so it must be checked on every repo (below).
- **Vercel issuer mode.** The issuer above is Vercel's team issuer. Check each Vercel project's OIDC setting uses team mode. In global mode the issuer is `https://oidc.vercel.com` and these patterns do not match.
- **GitHub subject formats.** GitHub repos created after July 15, 2026 put immutable IDs in the subject: `repo:<owner>@<owner-id>/<repo>@<repo-id>:<context>`. Older repos use `repo:<owner>/<repo>:<context>`. The `{,@<owner-id>}` and `{,@*}` parts match both. Karel finds the owner ID with `gh api orgs/<owner> --jq .id` (or `users/<owner>` for a personal account).
- **GitHub audience.** Varlock's plugin requests the token with no audience, so GitHub issues it for `https://github.com/<owner>` (checked in the plugin 2.1.3 source). Set exactly that audience on both GitHub identities. Infisical skips any of subject, audience, or claims left blank, so never leave them empty.

## Identity settings

For each of the four:

- **Remove Universal Auth.** Infisical creates every identity with Universal Auth. Remove it, so OIDC is the only way in.
- **Short access tokens.** Infisical's default access token TTL is 30 days. Set Access Token TTL and Max TTL to 900 seconds (15 minutes). A build or job needs one token for minutes.
- **Organization role:** No Access. Project roles grant what each identity reads.
- **Project role:** Viewer, on the one project the table names, and no additional privileges.

## The `production` environment on GitHub

`github-prod`'s pattern trusts any job in an environment named `production` in a listed repo. Before adding a repo to that pattern, count its maintainers (people with write access or above) with `gh api repos/<owner>/<repo>/collaborators --jq '[.[] | select(.permissions.push) | .login]'`, then confirm the rule that fits.

**Two or more maintainers:**

- the `production` environment exists, with Karel as a required reviewer and "Prevent self-review" on;
- its deployment branches are limited to `main` (or the repo's release branch);
- only Karel and the people he names can administer the repo, since a repo admin can change those rules.

**One maintainer (Karel alone):**

- the `production` environment exists, with deployment branches limited to `main` (or the repo's release branch);
- no required reviewer and no "Prevent self-review". Self-review would block the only maintainer's own prod runs;
- `main` only takes merged pull requests: a branch ruleset or protection on `main` requires a pull request, with no direct pushes and no bypass for anyone but Karel. That merge is the review;
- when a second maintainer gets write access, switch the repo to the stricter rule in the same change.

**The name is `production`, in lowercase.** GitHub matches environment names without regard to case, so a job with `environment: production` runs in an environment created as `Production`. But the OIDC token's subject carries the name as stored, `...:environment:Production`, and Infisical's subject patterns are case-sensitive, so the `github-prod` login fails with a 403. Either recreate the environment as `production` (its secrets and rules do not move with it, so Karel re-adds them), or make the pattern's last part `environment:{production,Production}`, which is safe because GitHub cannot have both in one repo. `migrate.sh doctor` checks the stored name and the branch rule. With the widened pattern, set `GH_PROD_ENV_ACCEPTED=Production` in `migrate.env`, and doctor reports the name as a warning instead of a failure.

Check the environment with `gh api repos/<owner>/<repo>/environments/production --jq '{rules: [.protection_rules[].type], branches: .deployment_branch_policy}'`, which prints rule types and branch policy only. Check `main` with `gh api repos/<owner>/<repo>/rules/branches/main --jq '[.[].type]'`, which must include `pull_request`. Required reviewers on a private repo need a paid GitHub plan. A repo with two or more maintainers that cannot have them does not go into `github-prod`'s pattern: stop and tell Karel. So does a one-maintainer repo whose `main` takes direct pushes.

## Onboarding a repo

Karel does these in the dashboard. Give him the list in this order:

1. Add the repo name to the `github-ci` and `github-prod` subject patterns, and the Vercel project name to the `vercel-preview` and `vercel-prod` patterns.
2. Add `vercel-preview` and `github-ci` to `<repo>` as Viewer.
3. Add `vercel-prod` and `github-prod` to `<repo>-prod` as Viewer, only after the `production` environment check above passed.

Do not create new identities. On Free that is 4 identities plus Karel, which is the 5 allowed.

## What sharing costs

Each identity serves every listed repo, so a listed repo's CI can read the `dev` and `staging` secrets of every other listed repo, and a listed Vercel project's preview can do the same. Prod is the same across repos, behind each repo's `production` environment and Vercel production deploys. Say this to Karel once per rollout, in the audit report.

Narrowing it needs one of: per-repo identities (unlimited on Pro and above, priced per identity), or Infisical's ABAC, which maps an OIDC claim such as `repository` to an attribute and conditions permissions on it. Check Karel's tier before proposing either.

## When a pattern does not fit

If a subject pattern cannot express what a repo needs (a second Vercel team, a repo in another GitHub owner, a job that needs prod without the `production` environment, a custom Vercel environment other than `staging`), stop and tell Karel. There is no room for a fifth machine identity on Free. Do not widen a pattern to make it fit, and do not give `vercel-preview` or `github-ci` a role on a `-prod` project. This is checkpoint 4.
