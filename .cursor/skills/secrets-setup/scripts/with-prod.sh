#!/usr/bin/env bash
# Runs one command with <repo>-prod's prod values, under your own Infisical
# login, from the folder you are in:
#
#   scripts/secrets/with-prod.sh -- bun run db:migrate
#
# With a user login, Infisical CLI 0.45 takes the project from the nearest
# .infisical.yaml and ignores --projectId, so inside the repo it would read
# <repo> (which has no prod) instead. This runs the CLI from a temp folder
# holding its own .infisical.yaml for <repo>-prod, then goes back to your
# folder for the command. Values reach only that command's environment.
set -euo pipefail
set +x
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
[ -f "${MIGRATE_CONFIG:-$HERE/migrate.env}" ] && . "${MIGRATE_CONFIG:-$HERE/migrate.env}"
[ -n "${INFISICAL_PROD_PROJECT_ID:-}" ] || { echo "with-prod: set INFISICAL_PROD_PROJECT_ID in scripts/secrets/migrate.env" >&2; exit 2; }
[ "${1:-}" = "--" ] && shift
[ $# -gt 0 ] || { echo "usage: with-prod.sh -- <command> [args...]" >&2; exit 2; }
ws="$(mktemp -d)"
trap 'rm -rf "$ws"' EXIT
printf 'workspaceId: "%s"\ndefaultEnvironment: "prod"\n' "$INFISICAL_PROD_PROJECT_ID" >"$ws/.infisical.yaml"
here="$PWD"
cd "$ws"
# shellcheck disable=SC2016 # $0 and $@ belong to the inner bash
infisical sm run --env=prod --projectId="$INFISICAL_PROD_PROJECT_ID" -- bash -c 'cd "$0" && "$@"' "$here" "$@"
