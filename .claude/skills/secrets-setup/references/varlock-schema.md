# Step 2: Varlock schema (PR 1)

No change to where values come from. After this PR, values still come from the host and local `.env` files, exactly as today. Only the schema, the validation, the typed `env`, and the drift change.

## One layer

Varlock's `.env.schema` holds everything about each var: where its value comes from, whether it is sensitive, and the validation rules. Code imports the typed `ENV` that Varlock generates. There is no t3-env, zod env schema, or hand-rolled `getEnv` next to it.

Once `varlock` is installed, read its own skill at `node_modules/varlock/skills/varlock/SKILL.md` for the current syntax, and the integration guide for the repo's framework. Where that skill and this one differ, this one decides the process (who handles values, checkpoints, PRs). Varlock's skill decides the syntax.

## `.env.schema`

- Start from `varlock init --agent` if there is no schema yet, then review every item. Its output is a draft.
- **One schema or several.** One `.env.schema` next to the deployed app is enough when the repo deploys one app and the rest are shared packages it imports: every var those packages read is that app's var. education-supply has one, `apps/web/.env.schema`. When two or more apps deploy separately and need different vars, give each app its own self-contained `.env.schema` and repeat the shared items in each, with a header line saying so. Not `@import`: `migrate.sh` reads one schema file per app, and `verify` copies only that file ([migrate.md](migrate.md#more-than-one-app)).
- List every var the code reads.
- Leave `@defaultSensitive` at its default (`true`), so every item is sensitive unless it is marked `@public`. Mark only truly public values `@public` (for example `NEXT_PUBLIC_*`). When unsure, leave it sensitive, with one exception:
- **Values that appear in responses or redirects must be `@public`.** An OAuth client ID (`GOOGLE_CLIENT_ID`) goes into the sign-in redirect, a publishable key or a DSN into the page. Left sensitive, leak prevention blocks the response at runtime: the build passes, and sign-in returns 500. `inventory` flags names that match a public pattern but are sensitive in the schema. Check each against how the code uses it.
- **Better Auth:** declare `BETTER_AUTH_SECRETS` `@required` by default, set to `1:<that environment's BETTER_AUTH_SECRET>`. A later rotation then adds `2:<new>` and nobody is signed out.
- Set `@currentEnv=$APP_ENV` with `APP_ENV=$VARLOCK_ENV`, marked `@public` and typed `enum(development, preview, staging, production, test)`, as in the Step 4 header ([runtime-oidc.md](runtime-oidc.md)). Varlock's `VARLOCK_ENV` reads `VERCEL_ENV` and detects test runners, so `.env.test` and the other env files load by name. PR 1 adds only these lines, not the plugin.
- Turn on TypeScript types with `@generateTsTypes(path=...)`, and commit the generated file if the repo commits other generated types. Otherwise make sure codegen runs before `typecheck`. The command is `varlock codegen`. `varlock typegen` is a deprecated alias: replace it in scripts and docs. The generated `env.d.ts` also declares Varlock's own `VARLOCK_ENV` and `VARLOCK_PLATFORM`. A test that compares the generated types with the schema's keys must leave out `VARLOCK_*`.
- PR 1 adds no `@plugin(@varlock/infisical-plugin)` and no `infisical()` resolvers. Those are PR 2.

## Moving validation off t3-env or zod

If the repo already has t3-env or a zod env schema, move each rule into the schema, then delete the old files and the `@t3-oss/*` dependency.

| t3-env / zod | Varlock |
| --- | --- |
| `z.string()` | omit `@type` |
| `z.string().min(1)` | `@required` (and no empty default) |
| `.optional()` | `@optional` |
| `.default("x")` | `NAME=x` in the schema |
| `z.string().url()` | `@type=url` |
| `z.string().email()` | `@type=email` |
| `z.string().startsWith("sk_")` | `@type=string(startsWith=sk_)` |
| `z.string().regex(/^re$/)` | `@type=string(matches=regex("^re$"))` |
| `z.enum([...])` | `@type=enum(a, b, c)` |
| `z.coerce.number()`, `.int()`, `.min()`, `.max()` | `@type=number` with its options |
| `z.coerce.boolean()` or `"true" \| "false"` | `@type=boolean` |
| required only in prod | `@required=forEnv(production)` (the `APP_ENV` value, not the Infisical environment `prod`) |
| `client:` with a public prefix | `@public` |
| `z.string().transform(s => s.split(","))`, comma list | `@type=array` (splits on `,`, trims, drops empties; `separator=";"` for another one) |
| comma list of a type, such as `z.array(z.coerce.number())` | `@type=array(number)`, `array(enum(us, eu))`, `array(email)`; options `minLength`, `maxLength`, `isLength`, `unique` |
| JSON array or object, `JSON.parse` plus a schema | `@type=array(..., format=json)`, `@type=record(number)` (typed values, `keyType=`), or `@type=simple-object` |
| `z.string().uuid()` | `@type=uuid` |
| `z.string().date()` | `@type=isoDate`, which also accepts week dates, ordinal dates, and a time, so add `matches` if the code needs exactly `YYYY-MM-DD` |
| `z.string().datetime()` | `@type=string(matches="^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$")` (single backslashes, tested), or the same check as a local plugin type. `isoDate` is looser than zod here: it accepts a bare date, no seconds, and offsets zod rejects by default |
| a duration such as `"5s"` parsed to ms | `@type=duration` |
| a custom format (`z.string().refine(...)`) | a data type in a local plugin (below) |

Arrays and records are typed in the generated `ENV` (`number[]`, `("us" | "eu")[]`, `Record<string, number>`), and a bad element fails validation with its index. Checked against varlock 1.24.0. Check the current Varlock data types before relying on an option this table does not show.

### Custom types

For a format no built-in type covers, register a data type in a local plugin and use it like a built-in one. Keep it next to the schema, for example `varlock/types.mjs`:

```js
import { plugin, ValidationError } from "varlock/plugin-lib";

plugin.name = "local-types";
plugin.registerDataType({
  name: "postgresUrl",
  coerce: (v) => String(v).trim(),
  validate: (v) => /^postgres(ql)?:\/\//.test(v) || new ValidationError("must be a postgres:// URL"),
});
```

```env-spec
# @plugin(./varlock/types.mjs)
# ---
# @type=postgresUrl
DATABASE_URL=
```

A plugin is code that runs on every load, so keep it to pure coerce and validate functions: no network, no file reads, no logging of values.

### What is left

A check across two vars (for example "set both or neither") has no data type. Express what you can with `@required=forEnv(...)` or `@required=if(...)`. Put the rest in one typed check next to where the code reads the vars, and list each one in the PR body.

## Typed `env` in code

- Switch every read to Varlock's `ENV` (`import { ENV } from "varlock/env"`), or to the framework integration's recommended access, which reads the same generated types. That covers direct `process.env.X`, `import.meta.env.X`, `Bun.env.X`, and t3-env's `env.X`.
- **An existing typed env module can stay.** If the repo already has its own typed proxy (for example `@education-supply/config/env`, typed from the generated types and reading `process.env` at call time), keep it instead of switching every read to `ENV`. Varlock's `ENV` throws when read before Varlock has loaded, and unit tests that change `process.env` on the fly need a proxy that reads it fresh. Then tell `varlock audit` about the proxy's reads, which it cannot see otherwise, in the schema header: `# @auditExtraPatterns(regex("\benv\.([A-Z][A-Z0-9_]*)"))`. Use single backslashes, as here. Doubled ones match nothing and fail silently, so confirm the audit flags a made-up `env.NOT_IN_SCHEMA` read once.
- Keep `process.env` only where a tool needs it that Varlock does not load (for example a config file read before Varlock runs), and say why in the PR body.
- Wire the framework integration (for example `@varlock/nextjs-integration` in `next.config.ts`), so validation, log redaction, leak prevention, and sourcemap scrubbing are on.

## Build-time checks

A missing or invalid var must fail `build`, not first show up at runtime.

- The framework integration validates during the build. Prove it in the PR body: `build` passes with placeholders, and fails with a clear message when one required var is removed.
- Unit tests and e2e load placeholders from a committed `.env.test` (selected by `@currentEnv`), not by skipping validation. Placeholders are obviously fake, such as `placeholder_STRIPE_SECRET_KEY`, never a real test-mode key.
- Never skip validation because `CI` is set. CI builds validate against placeholders or real values.
- Remove `SKIP_ENV_VALIDATION` and t3-env's `skipValidation` from code, workflows, and hosts.

## Drift check in CI

Add `varlock audit` to the repo's existing `Check` job, not a new job. It reports names the code reads that the schema lacks, and schema items the code never reads. Mark an item the code reads indirectly (a plugin's config, `_VARLOCK_ENV_KEY`, a var only a tool or the host reads, a value a Vercel integration manages such as `BLOB_READ_WRITE_TOKEN` or `SENTRY_AUTH_TOKEN`) with `@auditIgnore` and a one-line comment saying why. Confirm `varlock audit` exits non-zero on drift. Run it with `APP_ENV: test` in the job's `env:`, so it runs with no Infisical access. After PR 2 it resolves the bulk load too, and without `test` it tries to log in. Run it again after PR 2 adds the plugin. `varlock audit` scans only the paths it is given, and it does not descend into nested packages when given a parent folder such as `packages`. In a monorepo, pass each package the app reads from, for example from `apps/web`: `varlock audit -p .env.schema . ../../packages/*`. With a schema per app, run it once per app, each with its own schema and the packages that app uses. Confirm once that a made-up read in a shared package is flagged.

## Repo tooling

Fix these in PR 1. Each one broke a commit or a new VM during an earlier rollout.

- **lint-staged with only the generated types staged.** When the only staged file is the generated `env.d.ts`, which the linter ignores, a linter run on it fails with "Expected at least one target file" and blocks the commit. Turn a JSON config into a function-form `.lintstagedrc.mjs` that drops ignored generated files and runs nothing when the list is empty:

  ```js
  // Generated files are ignored by the linter; passing only those fails it.
  const GENERATED = /\/generated\//u;
  const quote = (f) => JSON.stringify(f);

  export default {
    "*.{ts,tsx,js,jsx,json,jsonc,css}": (files) => {
      const targets = files.filter((f) => !GENERATED.test(f));
      return targets.length > 0 ? [`ultracite fix --no-error-on-unmatched-pattern ${targets.map(quote).join(" ")}`] : [];
    },
  };
  ```

  Use the repo's own fix command and generated-path pattern. Confirm by staging only the generated file and committing.
- **Cursor and devcontainer install scripts** (`.cursor/install.sh`, `.devcontainer/post-create.sh`, or whatever writes a VM's `.env.local`) must write every var the schema newly requires, with a placeholder or a derived value. A VM created before the change already has its `.env.local`, so add a backfill step that appends a missing name, for example:

  ```bash
  if ! grep -q '^BETTER_AUTH_SECRETS=' apps/web/.env.local; then
    printf 'BETTER_AUTH_SECRETS=1:%s\n' "$(sed -n 's/^BETTER_AUTH_SECRET=//p' apps/web/.env.local)" >>apps/web/.env.local
  fi
  ```

  `migrate.sh add` lists each install script that does not mention a new name.
- **A new var after the move** goes through `migrate.sh add NAME [--public] [--required]`: the schema line, the `.env.test` placeholder, the e2e env entry, and `varlock codegen` in one step. Then Karel sets its values with `migrate.sh set NAME`.

## Drift cleanup

Fix the drift the audit found, in the same PR when it is small:

- Delete `.env.example` once the schema replaces it. The schema is the committed list of names.
- Add schema items for reads that had none, or remove the read.
- Remove validation skips.
- Replace README steps that copy prod values with `infisical run` (Step 7).

A host var nothing reads is `unused` in the plan, and `cleanup` lists it in Step 8. Do not ask Karel to delete it now.
