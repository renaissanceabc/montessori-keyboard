# Step 7: Leak prevention and hygiene

These go into PR 1 to PR 3, wherever they touch.

## In the schema

- **Every secret sensitive.** Leave `@defaultSensitive` at `true` and mark only public values `@public`. `varlock audit` keeps names aligned, but sensitivity is a review item: list each `@public` name in the PR body and say why it is public.
- **Redaction on, including stdout.** `@redact` defaults to redacting `console` calls only. Set `@redact={stdout=true}` in the header so piped and captured output (CI logs, Vercel build logs) is redacted too. Nothing sets `@redact=false`, `--no-redact-stdout`, or `_VARLOCK_REDACT_STDOUT=0` in CI or on a host.
- **Leak prevention on.** `@preventLeaks` stays at its default, so a sensitive value in a response or the client bundle fails. Do not add `@sensitive={preventLeaks=false}` to make a build pass. Find out why the value reached the client.
- **Short secrets.** Varlock warns on a sensitive value too short to redact safely. Lengthen it at the provider if you can. Use `@sensitive={allowShortValue=true}` only for a value that cannot be longer (a PIN), with a comment.
- **Telemetry off.** Commit `.varlock/config.json` with `{ "telemetryDisabled": true }`. Varlock's telemetry sends no keys or values, but it does send schema feature signals, and the repo should not depend on that being true.

## In CI

- **Scan output stays names-only.** On a finding, `varlock scan` prints the line around it with only that one value masked, so another secret on the same line (common in a minified bundle) prints in full, and the masked one keeps its first characters. Always run it through `scripts/secrets/scan-build.sh`, which drops the source lines (the only output indented four spaces) and passes on the exit code. Locations, names, and plaintext frozen-file paths still print, including paths with spaces. Commit it in PR 1, before any hook or build command calls it:

  ```bash
  #!/usr/bin/env bash
  # Run varlock scan, but drop the source line printed under each finding,
  # which can hold other values. Keeps file:line:col NAME and file paths.
  set -uo pipefail
  out=$(NO_COLOR=1 varlock scan "$@" 2>&1); code=$?
  printf '%s\n' "$out" | grep -v '^    ' || true
  exit "$code"
  ```

- **Scan the build output.** After the `Check` build (with `APP_ENV=test` placeholders), run `scripts/secrets/scan-build.sh .next/static` (or the host's client output folder, such as `dist`). It resolves every sensitive placeholder and exits 1 if one appears in the client output. Placeholders that are unique strings, such as `placeholder_STRIPE_SECRET_KEY`, make this reliable. Confirm once that it exits 1 when a placeholder is copied into a file in that folder.
- **On Vercel, scan with real values.** Add `scripts/secrets/scan-build.sh .next/static` after `next build` in the Vercel build command. It runs where the real values already are, prints only locations and names, and fails the deploy on a leak. Never call `varlock scan` there directly.

## On the laptop

- **Pre-commit.** `varlock scan` only finds values it can resolve, so on a laptop (where the fetch is off) it catches placeholders, not real keys. Add a pattern scanner for real keys: `infisical scan git-changes --staged --verbose --redact --no-color` in the repo's existing hook manager (or a plain `.git/hooks/pre-commit`). Do not use `infisical scan install --pre-commit-hook`: the hook it writes runs `--verbose` without `--redact` and prints each secret it finds. Never pass `--report-path`, since the report keeps the secrets. Add `scripts/secrets/scan-build.sh --staged` next to it, which is cheap.
- **Scripts that need prod credentials run under `infisical run`** with Karel's own login, never with a URL saved in `.env`. Change the README and `package.json` scripts to, for example, `scripts/secrets/with-prod.sh -- bun run db:migrate`. Not `infisical run --projectId=<prod-project-id> --env=prod` from inside the repo: with a user login, CLI 0.45 ignores `--projectId` when a `.infisical.yaml` is nearby, and reads `<repo>` instead ([runtime-oidc.md](runtime-oidc.md#local-development)). Remove any README step that copies prod values into a local file.

## In the repo and on GitHub

- **GitHub secret scanning and push protection turned on.** Karel turns these on in the repo's Settings, Code security. Put it on his list. On a private repo this may need GitHub Secret Protection. If it is not available, say so.
- **`.gitignore`** covers `.env`, `.env.local`, `.env.*.local`, and `.varlock-frozen-env`. Keep `.env.schema`, `.env.test`, `.infisical.yaml`, and `.varlock/config.json` committed. `.env.example` is gone once the schema replaces it.

## Not a sandbox

Varlock (`@proxy`) and Infisical (Agent Proxy) can both keep real keys away from a process by injecting them at a proxy. Neither stops code from using the credential it was given. Do not propose either as a reason to relax the rules in this skill.
