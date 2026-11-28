#!/usr/bin/env bash
# Moves this repo's env values from Vercel and 1Password into Infisical, one
# subcommand at a time. Shipped by devkit's secrets-setup skill: copy this
# file, lib/ and migrate.env.example to scripts/secrets/, then fill in
# scripts/secrets/migrate.env (no secrets in it).
#
# Run it on your own laptop, signed in to vercel, op, gh and infisical.
# Every subcommand prints names and statuses only, never a value, so its
# output can be pasted back to Claude as is.
#
#   scripts/secrets/migrate.sh doctor               preflight: tools, logins, links, projects, traps
#   scripts/secrets/migrate.sh inventory            names from Vercel, GitHub, 1Password, schema, code
#                                                   -> secrets-plan.yaml with a proposed class per name
#   scripts/secrets/migrate.sh compare              same / different / only-in-X across sources
#   scripts/secrets/migrate.sh import               plan's app-secret and app-public rows -> Infisical
#   scripts/secrets/migrate.sh verify               read back through another path, then varlock load
#   scripts/secrets/migrate.sh cleanup [--apply]    the exact vercel env rm list, per environment
#   scripts/secrets/migrate.sh add NAME [--public] [--required]   a new var after the move
#   scripts/secrets/migrate.sh set NAME             prompt (hidden) for its value in each environment
#   scripts/secrets/migrate.sh db-check --env prod|staging    the migration URL's role, table owner, CREATE, last migration;
#                                                             the app's and readonly URLs own nothing and stay in their lane
#   scripts/secrets/migrate.sh db-dryrun --env prod|staging   pending migrations in one transaction, always rolled back
#   scripts/secrets/migrate.sh smoke URL            auth entry points, pages and runtime log errors on a deploy
#
# Options for every subcommand:
#   --dry-run          say what would happen, change nothing
#   --env ENV          only this Infisical environment (dev, staging or prod);
#                      repeat it, or set IMPORT_ENVS="staging prod"
#
# Where values go: `vercel env pull`, `op read` and `infisical ... export`
# write into a private `mktemp -d` folder (mode 700, files 600) that is
# deleted on exit. Values are compared there as HMAC hashes under a random
# per-run key, and written to Infisical one file at a time as NAME=@file.
# They never go on an argument list, into a shell variable, or to the
# terminal. Works on macOS bash 3.2: no mapfile, no associative arrays.
#
# Output: one line per check, `STATUS NAME ENV DETAIL`. Exit status is 1 when
# any line is a failure (fail, missing, mismatch, conflict, sensitive,
# placeholder), 2 for a usage or setup error.
set -euo pipefail
set +x
umask 077

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${MIGRATE_ROOT:-$(cd "$HERE/../.." && pwd)}"
LIB="$HERE/lib"
CONFIG="${MIGRATE_CONFIG:-$HERE/migrate.env}"

usage() { sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; }

# ---------- settings ----------

# shellcheck source=/dev/null
[ -f "$CONFIG" ] && . "$CONFIG"
REPO_NAME="${REPO_NAME:-$(basename "$ROOT")}"
SCHEMA="${SCHEMA:-apps/web/.env.schema}"
APP_DIR="${APP_DIR:-$(dirname "$SCHEMA")}"
CODE_PATHS="${CODE_PATHS:-apps packages src}"
AUDIT_PATHS="${AUDIT_PATHS:-}" # varlock audit targets; empty = derived from CODE_PATHS
VERCEL_PROJECT="${VERCEL_PROJECT:-$REPO_NAME}"
VERCEL_CUSTOM_ENVS="${VERCEL_CUSTOM_ENVS:-}"
INFISICAL_PROJECT_ID="${INFISICAL_PROJECT_ID:-}"
INFISICAL_PROD_PROJECT_ID="${INFISICAL_PROD_PROJECT_ID:-}"
INFISICAL_PROJECT_SLUG="${INFISICAL_PROJECT_SLUG:-$REPO_NAME}"
INFISICAL_PROD_PROJECT_SLUG="${INFISICAL_PROD_PROJECT_SLUG:-$REPO_NAME-prod}"
INFISICAL_API_URL="${INFISICAL_API_URL:-https://app.infisical.com}"
# The app's folder in both projects, for a repo that deploys more than one app
# (/api, /share): each app's config names its own. / is the project root.
INFISICAL_PATH="${INFISICAL_PATH:-/}"
case "$INFISICAL_PATH" in /) ;; /*[!/]) ;; *) echo "INFISICAL_PATH must start with / and not end with one: $INFISICAL_PATH" >&2; exit 2 ;; esac
GH_REPO="${GH_REPO:-}"
VERCEL_TEAM="${VERCEL_TEAM:-}" # team slug in Vercel's OIDC subject; read from the API when empty
# The four shared machine identities, name:id (identities.md). Not secrets.
INFISICAL_IDENTITIES="${INFISICAL_IDENTITIES:-vercel-prod:07371204-f858-4069-a271-9b58533f687c vercel-preview:7d4a4c33-c8cd-4bbb-b06e-0e12a3111989 github-prod:ad6d0817-678b-4048-9e45-39a362f81b8a github-ci:1b91fd63-533d-4913-aa05-8acc29fac284}"
PROD_BRANCH="${PROD_BRANCH:-main}"
GH_PROD_ENV_ACCEPTED="${GH_PROD_ENV_ACCEPTED:-}" # set to Production once github-prod accepts that case
ENV_TEST="${ENV_TEST:-$APP_DIR/.env.test}"
E2E_ENV="${E2E_ENV:-}"
CODEGEN_CMD="${CODEGEN_CMD:-bunx varlock codegen}"
VARLOCK_BIN="${VARLOCK_BIN:-}"
INSTALL_SCRIPTS="${INSTALL_SCRIPTS:-.cursor/install.sh .devcontainer/post-create.sh}"
OP_MAP="${OP_MAP:-$HERE/op-map.txt}"
PLAN="${PLAN:-$HERE/secrets-plan.yaml}"
# Set SMOKE_PROVIDERS and SMOKE_JWKS empty for an app without Better Auth: smoke skips them.
SMOKE_PROVIDERS="${SMOKE_PROVIDERS-google}"
SMOKE_PATHS="${SMOKE_PATHS:-/ /admin}"
SMOKE_JWKS="${SMOKE_JWKS-/api/auth/jwks}"
SMOKE_SIGN_IN="${SMOKE_SIGN_IN:-/api/auth/sign-in/social}"
# Runtime log messages that mean the deploy is broken though every page loads.
# |-separated. Better Auth's JWKS error means the jwks row was encrypted with
# another BETTER_AUTH_SECRET; the other is Varlock's leak guard.
SMOKE_LOG_ERRORS="${SMOKE_LOG_ERRORS:-JWKS decryption failed|DETECTED LEAKED SENSITIVE CONFIG}"
SMOKE_LOG_SINCE="${SMOKE_LOG_SINCE:-30m}"
SMOKE_LOG_WAIT="${SMOKE_LOG_WAIT:-15}" # seconds for the smoke requests' logs to arrive
# Migrations: the owner role's URL, read only by the migration job (ci-oidc.md).
MIGRATE_URL_NAME="${MIGRATE_URL_NAME:-DATABASE_URL_MIGRATE}"
DB_PACKAGE="${DB_PACKAGE:-packages/db}"     # holds drizzle.config.* and resolves pg
MIGRATIONS_DIR="${MIGRATIONS_DIR:-drizzle}" # relative to DB_PACKAGE
MIGRATE_SCHEMA="${MIGRATE_SCHEMA:-$APP_DIR/migrate/.env.schema}" # the migration job's own schema
APP_URL_NAME="${APP_URL_NAME:-DATABASE_URL}"                    # logs in as app (references/db-roles.md)
READONLY_URL_NAME="${READONLY_URL_NAME:-DATABASE_URL_READONLY}" # logs in as readonly, for agents
DB_SCHEMAS="${DB_SCHEMAS:-public drizzle}"                       # the schemas the migrations own
case "$OP_MAP" in /*) ;; *) OP_MAP="$ROOT/$OP_MAP" ;; esac
case "$PLAN" in /*) ;; *) PLAN="$ROOT/$PLAN" ;; esac

cmd="${1:-}"
[ -n "$cmd" ] || { usage; exit 2; }
shift || true
dry_run=false
apply=false
only_envs=""
args=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry_run=true ;;
    --apply) apply=true ;;
    --env) shift; only_envs="$only_envs ${1:-}" ;;
    --env=*) only_envs="$only_envs ${1#--env=}" ;;
    -h | --help) usage; exit 0 ;;
    *) args="$args $1" ;;
  esac
  shift
done
ENVS="${only_envs:-${IMPORT_ENVS:-dev staging prod}}"
dry_flag=""
$dry_run && dry_flag=--dry-run
for env in $ENVS; do
  case "$env" in
    dev | staging | prod) ;;
    *) echo "environments are dev, staging and prod, not $env" >&2; exit 2 ;;
  esac
done

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
head -c 32 /dev/urandom >"$tmp/key"

failures=0
out() { # status name env detail
  printf '%-12s %-40s %-9s %s\n' "$1" "$2" "${3:--}" "${4:-}"
  case "$1" in
    fail | missing | mismatch | conflict | sensitive | placeholder | refused) failures=$((failures + 1)) ;;
  esac
}
fix() { printf '%-12s %s\n' "" "fix: $*"; }
finish() {
  if [ "$failures" -gt 0 ]; then
    echo "$failures problem(s)" >&2
    exit 1
  fi
  echo "done"
}
need_ids() {
  [ -n "$INFISICAL_PROJECT_ID" ] && [ -n "$INFISICAL_PROD_PROJECT_ID" ] || {
    echo "set INFISICAL_PROJECT_ID and INFISICAL_PROD_PROJECT_ID in $CONFIG" >&2
    exit 2
  }
  [ "$INFISICAL_PROJECT_ID" != "$INFISICAL_PROD_PROJECT_ID" ] || {
    echo "INFISICAL_PROJECT_ID and INFISICAL_PROD_PROJECT_ID must differ" >&2
    exit 2
  }
}
need_plan() {
  [ -f "$PLAN" ] || { echo "no $PLAN yet: run inventory first" >&2; exit 2; }
  node "$LIB/plan.mjs" check "$PLAN" || exit 2
}

# ---------- Infisical ----------

# Every write and the import's own reads go through inf(): it runs the call in
# a folder whose .infisical.yaml names the target project. With a user login,
# Infisical CLI 0.45 takes the project from the nearest .infisical.yaml and
# ignores --projectId, so a call from the repo would hit <repo> even for prod.
# --projectId goes before a `--`: after it, `infisical sm run` passes it to the
# command and calls the API with an empty project (400 "Missing project id").
# INFISICAL_PATH goes there too, for `sm run` and every `sm secrets` call but
# the folder ones (their --path is the parent). _INF_ROOT=1 leaves it out, to
# ask about the environment itself.
with_project() { # project-id infisical-args... -> _inf_args
  local project="$1" a placed=false flags
  shift
  flags=("--projectId=$project")
  if [ "$INFISICAL_PATH" != / ] && [ "${_INF_ROOT:-}" != 1 ] && [ "${1:-}" = sm ] &&
    { [ "${2:-}" = run ] || { [ "${2:-}" = secrets ] && [ "${3:-}" != folders ]; }; }; then
    flags+=("--path=$INFISICAL_PATH")
  fi
  _inf_args=()
  for a in "$@"; do
    if [ "$a" = -- ] && ! $placed; then _inf_args+=("${flags[@]}"); placed=true; fi
    _inf_args+=("$a")
  done
  $placed || _inf_args+=("${flags[@]}")
}
inf() { # project-id infisical-args...
  local project="$1" ws="$tmp/ws-$1"
  shift
  if [ ! -f "$ws/.infisical.yaml" ]; then
    mkdir -p "$ws"
    printf 'workspaceId: "%s"\ndefaultEnvironment: "dev"\n' "$project" >"$ws/.infisical.yaml"
  fi
  with_project "$project" "$@"
  (cd "$ws" && infisical "${_inf_args[@]}")
}

# verify reads through another path: a folder with no .infisical.yaml in it
# or above it, so --projectId is the only thing naming the project.
inf_bare() { # project-id infisical-args...
  local project="$1" dir="$tmp/bare"
  shift
  mkdir -p "$dir"
  local d="$dir"
  while [ "$d" != / ]; do
    if [ -f "$d/.infisical.yaml" ]; then
      echo "verify needs a folder with no .infisical.yaml above it, found $d/.infisical.yaml (set TMPDIR)" >&2
      exit 2
    fi
    d="$(dirname "$d")"
  done
  with_project "$project" "$@"
  (cd "$dir" && infisical "${_inf_args[@]}")
}

# GET an Infisical API path under Karel's own login. Writes the body to the
# file and prints the HTTP code (000 when there is no login). Only names and
# settings come back from the paths used here, never a secret value.
inf_api() { # path out-file
  local tok="$tmp/token" hdr="$tmp/auth-header" code=000
  if infisical user get token --plain >"$tok" 2>/dev/null && [ -s "$tok" ]; then
    printf 'Authorization: Bearer %s\n' "$(cat "$tok")" >"$hdr"
    code="$(curl -s -o "$2" -w '%{http_code}' -H @"$hdr" "$INFISICAL_API_URL$1" 2>/dev/null || echo 000)"
  fi
  rm -f "$tok" "$hdr"
  echo "$code"
}

project_for() { if [ "$1" = prod ]; then echo "$INFISICAL_PROD_PROJECT_ID"; else echo "$INFISICAL_PROJECT_ID"; fi; }
slug_for() { if [ "$1" = prod ]; then echo "$INFISICAL_PROD_PROJECT_SLUG"; else echo "$INFISICAL_PROJECT_SLUG"; fi; }
app_env_for() { case "$1" in dev) echo development ;; staging) echo preview ;; prod) echo production ;; esac; }

# env_state project env [path] -> ok, absent (404: no such environment, or
# no such folder when a path is given) or error. Without a path it asks about
# the environment's root, whatever INFISICAL_PATH is.
env_state() {
  local rc=0
  if [ -n "${3:-}" ]; then
    inf "$1" sm secrets export --env="$2" --format=json >/dev/null 2>"$tmp/err" || rc=$?
  else
    _INF_ROOT=1 inf "$1" sm secrets export --env="$2" --format=json >/dev/null 2>"$tmp/err" || rc=$?
  fi
  if [ "$rc" -eq 0 ]; then
    echo ok
  elif grep -qiE "404|not found|does not exist" "$tmp/err"; then
    echo absent
  else
    echo error
  fi
  rm -f "$tmp/err"
}

# doctor: whether this app's folder exists in an environment that does.
folder_line() { # project slug env
  [ "$INFISICAL_PATH" = / ] && return 0
  case "$(env_state "$1" "$3" path)" in
    ok) out ok "infisical:$2$INFISICAL_PATH" "$3" ;;
    absent) out warn "infisical:$2$INFISICAL_PATH" "$3" "no such folder yet: import creates it" ;;
    *) out fail "infisical:$2$INFISICAL_PATH" "$3" "cannot read the folder" ;;
  esac
}

# import: create this app's folder (and its parents) where it is missing.
ensure_folder() { # project env -> 0, or 1 with the error in $tmp/err
  [ "$INFISICAL_PATH" = / ] && return 0
  [ "$(env_state "$1" "$2" path)" = ok ] && return 0
  local parent=/ part rest="${INFISICAL_PATH#/}"
  while [ -n "$rest" ]; do
    part="${rest%%/*}"
    [ "$part" = "$rest" ] && rest="" || rest="${rest#*/}"
    inf "$1" sm secrets folders create --name="$part" --path="$parent" --env="$2" >/dev/null 2>"$tmp/err" ||
      grep -qiE "already exists|duplicate" "$tmp/err" || return 1
    if [ "$parent" = / ]; then parent="/$part"; else parent="$parent/$part"; fi
  done
  rm -f "$tmp/err"
}

# Hashes of what Infisical holds (NAME<TAB>hash, or NAME<TAB>placeholder).
infisical_hashes() { # project env out-file [bare]
  local json="$tmp/export.json"
  if [ "${4:-}" = bare ]; then
    inf_bare "$1" sm secrets export --env="$2" --format=json >"$json" 2>/dev/null || { rm -f "$json"; return 1; }
  else
    inf "$1" sm secrets export --env="$2" --format=json >"$json" 2>/dev/null || { rm -f "$json"; return 1; }
  fi
  node "$LIB/env-file.mjs" hash-json "$json" "$tmp/key" >"$3"
  rm -f "$json"
}

# ---------- Vercel ----------

vercel_pull() { # vercel-env file
  (cd "$ROOT/$APP_DIR" && vercel env pull "$2" --environment="$1" --yes >/dev/null 2>&1)
}
# `vercel api` (CLI 50+) gives integration markers and custom environments.
vercel_api() { (cd "$ROOT/$APP_DIR" && vercel api "$1" 2>/dev/null); }
custom_envs() {
  if [ -s "$tmp/custom-envs" ]; then cat "$tmp/custom-envs"; return; fi
  local listed
  if listed="$(vercel_api "/v9/projects/$VERCEL_PROJECT/custom-environments" | jq -r '.environments[]?.slug' 2>/dev/null)" && [ -n "$listed" ]; then
    echo "$listed" >"$tmp/custom-envs"
  else
    for e in $VERCEL_CUSTOM_ENVS; do echo "$e"; done >"$tmp/custom-envs"
  fi
  cat "$tmp/custom-envs"
}
# Vercel environment an Infisical environment imports from.
vercel_source() { # env pick
  case "$1" in
    dev) echo development ;;
    prod) echo production ;;
    staging) if [ "${2:--}" = staging ]; then echo staging; else echo preview; fi ;;
  esac
}
pulled() { # vercel-env -> file path, pulled once per run
  local f="$tmp/vercel-$1.env"
  if [ ! -f "$f" ]; then
    vercel_pull "$1" "$f" || { echo "vercel env pull failed for $1 (is $APP_DIR linked? run vercel link there)" >&2; exit 1; }
  fi
  echo "$f"
}
vercel_hashes() { # vercel-env -> hash file
  local h="$tmp/vh-$1"
  [ -f "$h" ] || node "$LIB/env-file.mjs" hash "$(pulled "$1")" "$tmp/key" >"$h"
  echo "$h"
}
vercel_state() { # vercel-env name -> set/empty/sensitive/creds
  local s
  s="$(node "$LIB/env-file.mjs" names "$(pulled "$1")" | awk -F'\t' -v n="$2" '$1 == n { print $2 }')"
  echo "${s:-empty}"
}

# Vercel environments that feed an Infisical environment.
vercel_feeds() { case "$1" in dev) echo development ;; prod) echo production ;; staging) echo preview; custom_envs ;; esac; }
hidden_where() { # name env -> the Vercel environments that hide it (Sensitive), space separated
  local ve w=""
  for ve in $(vercel_feeds "$2"); do
    if [ "$(vercel_state "$ve" "$1")" = sensitive ]; then w="$w $ve"; fi
  done
  echo "${w# }"
}

# ---------- 1Password ----------

map_lookup() { # name env -> op reference
  [ -f "$OP_MAP" ] || return 1
  awk -F'|' -v n="$1" -v e="$2" '
    /^[[:space:]]*(#|$)/ { next }
    $1 == n && ($2 == e || $2 == "all") { print $3; found = 1; exit }
    END { exit found ? 0 : 1 }
  ' "$OP_MAP"
}
op_hash() { # name ref -> hash on stdout (empty when unreadable)
  local f="$tmp/op-value"
  if op read --no-newline "$2" >"$f" 2>/dev/null; then
    node "$LIB/env-file.mjs" hash-raw "$1" "$f" "$tmp/key" | cut -f2
  fi
  rm -f "$f"
}
hash_of() { awk -F'\t' -v n="$2" '$1 == n { print $2 }' "$1"; }
op_line() { echo "$1|$2|op://<vault>/<item>/$1"; }
# A name Vercel hides with no op-map.txt line: nothing can prove that Infisical
# holds the value the host had. education-supply's prod BETTER_AUTH_SECRET was
# such a name, and sign-in broke with no error. Returns 1 when it reported.
hidden_unmapped() { # name env
  local where
  map_lookup "$1" "$2" >/dev/null && return 0
  where="$(hidden_where "$1" "$2")"
  [ -n "$where" ] || return 0
  out "$([ "$2" = prod ] && echo fail || echo warn)" "$1" "$2" "vercel:${where// /,vercel:} hides it and op-map.txt has no line: nothing proves Infisical holds the same value"
  fix "add to $(basename "$OP_MAP"): $(op_line "$1" "$2")"
  return 1
}

# ---------- plan ----------

plan_rows() { node "$LIB/plan.mjs" rows "$PLAN"; }
# Rows are read as: name c_dev c_staging c_prod integ pick req
pick_class() { case "$1" in dev) echo "$c_dev" ;; staging) echo "$c_staging" ;; prod) echo "$c_prod" ;; esac; }
is_required() { [ "$2" = all ] || { [ "$2" = prod ] && [ "$1" = prod ]; }; }

# ========== doctor ==========

doctor() {
  local t
  for t in infisical vercel op gh node jq; do
    if command -v "$t" >/dev/null 2>&1; then out ok "tool:$t"; else
      out fail "tool:$t" - "not on PATH"
      case "$t" in
        vercel) fix "bun add -g vercel && vercel login" ;;
        infisical) fix "brew install infisical/get-cli/infisical && infisical login" ;;
        op) fix "brew install 1password-cli, then turn on CLI integration in the 1Password app" ;;
        gh) fix "brew install gh && gh auth login" ;;
        *) fix "brew install $t" ;;
      esac
    fi
  done
  if command -v bun >/dev/null 2>&1; then out ok tool:bun; else out warn tool:bun - "not on PATH; add uses node only, codegen needs bun"; fi

  if command -v vercel >/dev/null 2>&1; then
    if vercel whoami >/dev/null 2>&1; then out ok login:vercel; else out fail login:vercel; fix "vercel login"; fi
    local pj="$ROOT/$APP_DIR/.vercel/project.json" linked
    if [ -f "$pj" ]; then
      linked="$(jq -r '.projectName // empty' "$pj")"
      if [ -z "$linked" ]; then out warn vercel-link - "linked, project name not recorded; check it is $VERCEL_PROJECT"
      elif [ "$linked" = "$VERCEL_PROJECT" ]; then out ok vercel-link - "$APP_DIR -> $linked"
      else out fail vercel-link - "$APP_DIR is linked to $linked, not $VERCEL_PROJECT"; fix "cd $APP_DIR && vercel link --project $VERCEL_PROJECT --yes"; fi
    elif [ -f "$ROOT/.vercel/repo.json" ] && jq -e --arg p "$VERCEL_PROJECT" '.projects[]? | select(.name == $p)' "$ROOT/.vercel/repo.json" >/dev/null 2>&1; then
      # `vercel link --repo`: one repo.json at the root lists every project.
      out ok vercel-link - "repo link -> $VERCEL_PROJECT"
    else
      out fail vercel-link - "$APP_DIR is not linked"; fix "cd $APP_DIR && vercel link --project $VERCEL_PROJECT --yes"
    fi
    if vercel_api "/v9/projects/$VERCEL_PROJECT/custom-environments" >/dev/null; then out ok vercel-api - "integration markers and custom environments come from the API"
    else out warn vercel-api - "no \`vercel api\`: inventory uses VERCEL_CUSTOM_ENVS (${VERCEL_CUSTOM_ENVS:-none}) and known integration names"; fix "bun add -g vercel@latest"; fi
  fi
  if command -v op >/dev/null 2>&1; then
    if op whoami >/dev/null 2>&1 || op vault list >/dev/null 2>&1; then out ok login:op; else out fail login:op; fix "op signin"; fi
  fi
  if command -v gh >/dev/null 2>&1; then
    if gh auth status >/dev/null 2>&1; then out ok login:gh; else out fail login:gh; fix "gh auth login"; fi
  fi

  if [ -z "$INFISICAL_PROJECT_ID" ] || [ -z "$INFISICAL_PROD_PROJECT_ID" ]; then
    out fail infisical-ids - "INFISICAL_PROJECT_ID / INFISICAL_PROD_PROJECT_ID not set in $CONFIG"
    fix "create $REPO_NAME and $REPO_NAME-prod in the Infisical dashboard and put both IDs in $CONFIG"
  elif [ "$INFISICAL_PROJECT_ID" = "$INFISICAL_PROD_PROJECT_ID" ]; then
    out fail infisical-ids - "the two project IDs are the same"
  elif command -v infisical >/dev/null 2>&1; then
    local env state
    for env in dev staging; do
      state="$(env_state "$INFISICAL_PROJECT_ID" "$env")"
      case "$state" in
        ok) out ok "infisical:$INFISICAL_PROJECT_SLUG" "$env"; folder_line "$INFISICAL_PROJECT_ID" "$INFISICAL_PROJECT_SLUG" "$env" ;;
        absent) out fail "infisical:$INFISICAL_PROJECT_SLUG" "$env" "no such environment"; fix "add environment slug '$env' to $INFISICAL_PROJECT_SLUG in the dashboard" ;;
        *) out fail "infisical:$INFISICAL_PROJECT_SLUG" "$env" "cannot read (login or project ID?)"; fix "infisical login, then check INFISICAL_PROJECT_ID" ;;
      esac
    done
    state="$(env_state "$INFISICAL_PROJECT_ID" prod)"
    if [ "$state" = absent ]; then out ok "infisical:$INFISICAL_PROJECT_SLUG" prod "absent, as it must be"
    elif [ "$state" = ok ]; then out fail "infisical:$INFISICAL_PROJECT_SLUG" prod "exists: a prod write aimed at the wrong project would succeed silently"; fix "delete environment 'prod' from $INFISICAL_PROJECT_SLUG in the dashboard"
    else out fail "infisical:$INFISICAL_PROJECT_SLUG" prod "cannot tell"; fi
    state="$(env_state "$INFISICAL_PROD_PROJECT_ID" prod)"
    case "$state" in
      ok) out ok "infisical:$INFISICAL_PROD_PROJECT_SLUG" prod; folder_line "$INFISICAL_PROD_PROJECT_ID" "$INFISICAL_PROD_PROJECT_SLUG" prod ;;
      absent) out fail "infisical:$INFISICAL_PROD_PROJECT_SLUG" prod "no such environment"; fix "add environment slug 'prod' to $INFISICAL_PROD_PROJECT_SLUG" ;;
      *) out fail "infisical:$INFISICAL_PROD_PROJECT_SLUG" prod "cannot read (login or project ID?)"; fix "infisical login, then check INFISICAL_PROD_PROJECT_ID" ;;
    esac
    for env in dev staging; do
      [ "$(env_state "$INFISICAL_PROD_PROJECT_ID" "$env")" = ok ] && out warn "infisical:$INFISICAL_PROD_PROJECT_SLUG" "$env" "exists; the prod project should hold prod only" && fix "delete environment '$env' from $INFISICAL_PROD_PROJECT_SLUG"
    done
  fi

  command -v infisical >/dev/null 2>&1 && identities_check

  # The .infisical.yaml trap: the repo's file decides the project for every
  # user-login call made inside the repo, whatever --projectId says.
  local yaml="$ROOT/.infisical.yaml" ws
  if [ -f "$yaml" ]; then
    ws="$(sed -n 's/^workspaceId: *"\{0,1\}\([^"]*\)"\{0,1\} *$/\1/p' "$yaml")"
    if [ "$ws" = "$INFISICAL_PROD_PROJECT_ID" ] && [ -n "$ws" ]; then out fail infisical-yaml - ".infisical.yaml points at the prod project"; fix "infisical init and pick $INFISICAL_PROJECT_SLUG"
    elif [ "$ws" = "$INFISICAL_PROJECT_ID" ]; then out ok infisical-yaml - "points at $INFISICAL_PROJECT_SLUG; migrate.sh never runs infisical from the repo"
    else out fail infisical-yaml - "workspaceId is not INFISICAL_PROJECT_ID"; fix "infisical init and pick $INFISICAL_PROJECT_SLUG"; fi
  else
    out warn infisical-yaml - "none yet; commit one from \`infisical init\` (pick $INFISICAL_PROJECT_SLUG) in PR 2"
  fi
  local extra
  extra="$(cd "$ROOT" && find . -name node_modules -prune -o -name .infisical.yaml -print 2>/dev/null | grep -v '^\./\.infisical\.yaml$' || true)"
  [ -z "$extra" ] || { out fail infisical-yaml - "more than one .infisical.yaml: $(echo "$extra" | tr '\n' ' ')"; fix "keep only the repo root's"; }

  if [ -n "$INFISICAL_PROJECT_ID" ] && [ -f "$ROOT/$SCHEMA" ]; then
    if grep -q "$INFISICAL_PROJECT_ID" "$ROOT/$SCHEMA" && grep -q "$INFISICAL_PROD_PROJECT_ID" "$ROOT/$SCHEMA"; then out ok schema-ids - "both project IDs are in $SCHEMA"
    else out warn schema-ids - "$SCHEMA does not carry both project IDs yet (fine before PR 2)"; fi
  fi

  # The GitHub environment matters only to github-prod; a repo whose CI reads
  # no values leaves it out of INFISICAL_IDENTITIES (Vercel identities only).
  if [ -n "$GH_REPO" ] && [ "${INFISICAL_IDENTITIES#*github-prod:}" = "$INFISICAL_IDENTITIES" ]; then
    out ok gh-env - "skipped: github-prod is not in INFISICAL_IDENTITIES"
  elif [ -n "$GH_REPO" ] && command -v gh >/dev/null 2>&1; then
    local names exact other
    names="$(gh api "repos/$GH_REPO/environments" --jq '.environments[].name' 2>/dev/null || true)"
    exact="$(echo "$names" | grep -x production || true)"
    other="$(echo "$names" | grep -ix production | grep -vx production || true)"
    if [ -n "$exact" ]; then out ok gh-env - "production"
    elif [ -n "$other" ] && [ "$other" = "$GH_PROD_ENV_ACCEPTED" ]; then out warn gh-env - "named '$other', which github-prod's subject must accept: environment:{production,Production}"
    elif [ -n "$other" ]; then out fail gh-env - "named '$other': the OIDC subject carries the stored case and Infisical's patterns are case-sensitive"; fix "make github-prod's subject end in environment:{production,Production}, or recreate the environment as 'production'"
    else out fail gh-env - "no production environment"; fix "gh api -X PUT repos/$GH_REPO/environments/production"; fi
    local envname="${exact:-$other}"
    if [ -n "$envname" ]; then
      local policy
      policy="$(gh api "repos/$GH_REPO/environments/$envname" --jq '.deployment_branch_policy | if . == null then "none" elif .custom_branch_policies then "custom" else "protected" end' 2>/dev/null || echo none)"
      if [ "$policy" = custom ]; then
        if gh api "repos/$GH_REPO/environments/$envname/deployment-branch-policies" --jq '.branch_policies[].name' 2>/dev/null | grep -qx "$PROD_BRANCH"; then out ok gh-env-branch - "$envname deploys from $PROD_BRANCH only"
        else out fail gh-env-branch - "$envname's branch rule does not name $PROD_BRANCH"; fix "Settings > Environments > $envname > Deployment branches: Selected branches, add $PROD_BRANCH"; fi
      elif [ "$policy" = protected ]; then out ok gh-env-branch - "$envname deploys from protected branches"
      else out fail gh-env-branch - "$envname accepts any branch"; fix "Settings > Environments > $envname > Deployment branches: Selected branches, add $PROD_BRANCH"; fi
    fi
  elif [ -z "$GH_REPO" ]; then
    out warn gh-env - "GH_REPO not set in $CONFIG; skipped"
  fi
  finish
}

# The four shared identities' OIDC settings and project roles, read through
# the API under Karel's login and checked against this repo's real subjects.
# A subject Infisical can never match fails only at the first build that
# uses it, which for vercel-prod is the prod build after promotion.
identities_check() {
  local d="$tmp/identities" pair name id code team meta
  mkdir -p "$d"
  if ! infisical user get token --plain >/dev/null 2>&1; then
    out warn identities - "no Infisical user login; identity checks skipped"
    fix "infisical login"
    return 0
  fi
  team="$VERCEL_TEAM"
  if [ -z "$team" ] && command -v vercel >/dev/null 2>&1; then
    local org
    org="$(jq -r '.orgId // empty' "$ROOT/$APP_DIR/.vercel/project.json" 2>/dev/null || true)"
    [ -z "$org" ] || team="$(vercel_api "/v2/teams/$org" | jq -r '.slug // empty' 2>/dev/null || true)"
  fi
  if [ -z "$team" ]; then
    out warn identities - "Vercel team slug unknown; set VERCEL_TEAM in $CONFIG"
    team="<team-slug>"
  fi
  meta='{}'
  if [ -n "$GH_REPO" ] && command -v gh >/dev/null 2>&1; then
    meta="$(gh api "repos/$GH_REPO" --jq '{id, ownerId: .owner.id, created: .created_at}' 2>/dev/null || echo '{}')"
  fi
  : >"$d/list.jsonl"
  for pair in $INFISICAL_IDENTITIES; do
    name="${pair%%:*}"
    id="${pair#*:}"
    code="$(inf_api "/api/v1/auth/oidc-auth/identities/$id" "$d/$id.oidc")"
    [ "$code" = 200 ] || echo '{}' >"$d/$id.oidc"
    code="$(inf_api "/api/v1/auth/universal-auth/identities/$id" "$d/$id.ua")"
    jq -nc --arg name "$name" --arg id "$id" --arg ua "$code" --slurpfile o "$d/$id.oidc" \
      '{name: $name, id: $id, oidc: ($o[0].identityOidcAuth // null), universalAuth: (if $ua == "200" then true elif $ua == "404" then false else null end)}' >>"$d/list.jsonl"
  done
  local which pid
  for which in main prod; do
    if [ "$which" = prod ]; then pid="$INFISICAL_PROD_PROJECT_ID"; else pid="$INFISICAL_PROJECT_ID"; fi
    if [ -n "$pid" ] && [ "$(inf_api "/api/v2/workspace/$pid/identity-memberships" "$d/$which.members")" = 200 ]; then
      jq -c '[.identityMemberships[]? | {id: (.identity.id // .identityId), roles: [.roles[]?.role]}]' "$d/$which.members" >"$d/$which.m" 2>/dev/null || echo null >"$d/$which.m"
    else
      echo null >"$d/$which.m"
    fi
  done
  jq -n --slurpfile ids "$d/list.jsonl" --slurpfile main "$d/main.m" --slurpfile prod "$d/prod.m" \
    --argjson meta "$meta" --arg team "$team" --arg project "$VERCEL_PROJECT" --arg repo "$GH_REPO" \
    --arg custom "$(custom_envs 2>/dev/null | tr '\n' ' ')" --arg prodEnv "${GH_PROD_ENV_ACCEPTED:-production}" \
    --arg pid "$INFISICAL_PROJECT_ID" --arg ppid "$INFISICAL_PROD_PROJECT_ID" \
    --arg slug "$INFISICAL_PROJECT_SLUG" --arg pslug "$INFISICAL_PROD_PROJECT_SLUG" '{
      identities: $ids, members: {main: $main[0], prod: $prod[0]},
      vercelTeam: $team, vercelProject: $project, customEnvs: ($custom | split(" ") | map(select(. != ""))),
      ghRepo: $repo, ghOwnerId: ($meta.ownerId // null), ghRepoId: ($meta.id // null),
      ghNewFormat: (($meta.created // "2000") > "2026-07-15"), ghProdEnv: $prodEnv,
      projectId: $pid, prodProjectId: $ppid, slug: $slug, prodSlug: $pslug
    }' >"$d/facts.json"
  local status label detail
  while IFS="$(printf '\t')" read -r status label detail <&3; do
    if [ "$status" = fix ]; then fix "$detail"; else out "$status" "$label" - "$detail"; fi
  done 3< <(node "$LIB/oidc.mjs" check "$d/facts.json")
  rm -rf "$d"
}

# ========== inventory ==========

inventory() {
  local inv="$tmp/inv" e f ie
  mkdir -p "$inv/vercel" "$inv/github" "$inv/op"
  [ -f "$ROOT/$SCHEMA" ] || { echo "no schema at $SCHEMA (set SCHEMA in $CONFIG)" >&2; exit 2; }

  # Vercel: names and a state per name (set, empty, sensitive, creds).
  for e in development preview production $(custom_envs); do
    f="$(pulled "$e")"
    node "$LIB/env-file.mjs" names "$f" >"$inv/vercel/$e.names"
    out ok "vercel:$e" - "$(wc -l <"$inv/vercel/$e.names" | tr -d ' ') names, $(grep -c $'\tsensitive$' "$inv/vercel/$e.names" || true) hidden"
    # Not `$(case ... in x) ...)`: macOS bash 3.2 ends the substitution at the pattern's `)`.
    case "$e" in development) ie=dev ;; production) ie=prod ;; *) ie=staging ;; esac
    awk -F'\t' '$2 == "sensitive" { print $1 }' "$inv/vercel/$e.names" | while read -r name; do
      out hidden "$name" "$ie" "Sensitive on vercel:$e"
    done
  done
  custom_envs >"$inv/vercel/custom-envs"
  local api
  if api="$(vercel_api "/v10/projects/$VERCEL_PROJECT/env")" && [ -n "$api" ]; then
    echo "$api" | jq -r '.envs[]? | select(.configurationId != null) | .key' | sort -u >"$inv/vercel/integration.names"
    # Name and the integration that writes it: names that share a configuration
    # tell plan.mjs which provider it is (SUPABASE_* beside POSTGRES_URL).
    echo "$api" | jq -r '.envs[]? | select(.configurationId != null) | [.key, .configurationId] | @tsv' | sort -u >"$inv/vercel/integration.tsv"
    vercel_api "/v9/projects/$VERCEL_PROJECT/custom-environments" |
      jq -r '.environments[]? | select((.domains // []) | length > 0) | .slug' >"$inv/vercel/custom-domains" || true
    out ok vercel:api - "$(wc -l <"$inv/vercel/integration.names" | tr -d ' ') integration-managed names"
  else
    for e in ${CUSTOM_DOMAIN_ENVS:-$VERCEL_CUSTOM_ENVS}; do echo "$e"; done >"$inv/vercel/custom-domains"
    out warn vercel:api - "unavailable: integration names guessed from known integrations"
  fi

  # GitHub: Actions secrets and variables, repo and environment level.
  if [ -n "$GH_REPO" ]; then
    {
      gh secret list --repo "$GH_REPO" --json name --jq '.[].name' 2>/dev/null || true
      for e in $(gh api "repos/$GH_REPO/environments" --jq '.environments[].name' 2>/dev/null || true); do
        gh secret list --repo "$GH_REPO" --env "$e" --json name --jq '.[].name' 2>/dev/null || true
      done
    } | sort -u >"$inv/github/secrets.names"
    gh variable list --repo "$GH_REPO" --json name --jq '.[].name' 2>/dev/null | sort -u >"$inv/github/variables.names" || true
    out ok github - "$(wc -l <"$inv/github/secrets.names" | tr -d ' ') secrets, $(wc -l <"$inv/github/variables.names" | tr -d ' ') variables"
  fi
  if [ -d "$ROOT/.github/workflows" ]; then
    grep -rhoE '(secrets|vars)\.[A-Z_][A-Z0-9_]*' "$ROOT/.github/workflows" 2>/dev/null | sed 's/^[a-z]*\.//' | grep -v '^GITHUB_TOKEN$' | sort -u >"$inv/github/workflow-refs" || true
  fi

  # 1Password: each op-map.txt reference resolves (value to /dev/null).
  if [ -f "$OP_MAP" ]; then
    local name env ref status
    while IFS='|' read -r name env ref <&3; do
      case "$name" in '' | \#*) continue ;; esac
      status=missing
      op read --no-newline "$ref" >/dev/null 2>&1 && status=ok
      printf '%s\t%s\t%s\t%s\n' "$name" "$env" "$ref" "$status" >>"$inv/op.tsv"
      out "$([ $status = ok ] && echo ok || echo fail)" "op:$name" "$env" "$([ $status = ok ] && echo resolves || echo 'reference does not resolve')"
    done 3<"$OP_MAP"
  fi

  # Schema and code.
  node "$LIB/scan.mjs" schema "$ROOT/$SCHEMA" >"$inv/schema.tsv"
  # shellcheck disable=SC2086
  node "$LIB/scan.mjs" code "$ROOT" $CODE_PATHS >"$inv/code.tsv"
  # shellcheck disable=SC2086
  node "$LIB/scan.mjs" client "$ROOT" $CODE_PATHS >"$inv/client.tsv"
  # shellcheck disable=SC2086
  node "$LIB/scan.mjs" migrate "$ROOT" $CODE_PATHS >"$inv/migrate.tsv"
  # shellcheck disable=SC2086
  node "$LIB/scan.mjs" uses "$ROOT" better-auth $CODE_PATHS && touch "$inv/better-auth" || true
  varlock_audit

  MIGRATE_URL_NAME="$MIGRATE_URL_NAME" node "$LIB/plan.mjs" build "$inv" "$PLAN" ${dry_flag:+"$dry_flag"} || exit 1
  [ -f "$PLAN" ] && prefill_op_map
  local file
  while IFS="$(printf '\t')" read -r file name <&3; do
    out warn "$name" - "read straight from process.env in client file $file: it skips the repo's fallbacks; read it on the server or through the typed env"
  done 3<"$inv/client.tsv"
  finish
}

# A commented op-map.txt line for every app name Vercel hides that has no
# line yet. Karel fills in the vault and item and uncomments it.
prefill_op_map() {
  local name c_dev c_staging c_prod integ pick req e klass line
  while IFS="$(printf '\t')" read -r name c_dev c_staging c_prod integ pick req <&3; do
    for e in dev staging prod; do
      klass="$(pick_class "$e")"
      case "$klass" in app-secret | app-public) ;; *) continue ;; esac
      [ -n "$(hidden_where "$name" "$e")" ] || continue
      map_lookup "$name" "$e" >/dev/null && continue
      line="$(op_line "$name" "$e")"
      if [ -f "$OP_MAP" ] && grep -qF "# $name|$e|" "$OP_MAP"; then
        out todo "$name" "$e" "Vercel hides it: fill in and uncomment its line in $(basename "$OP_MAP")"
      elif $dry_run; then
        out would-add "$name" "$e" "# $line to $(basename "$OP_MAP")"
      else
        [ -f "$OP_MAP" ] || echo "# NAME|env|op://vault/item/field (see the skill's op-map.txt)" >"$OP_MAP"
        echo "# $line" >>"$OP_MAP"
        out todo "$name" "$e" "Vercel hides it: added a commented line to $(basename "$OP_MAP"); fill in the vault and item, then uncomment it"
      fi
    done
  done 3< <(plan_rows)
}

# The folders `varlock audit` scans. AUDIT_PATHS (repo-relative, as the repo's
# own env:audit script passes them) wins. Otherwise each CODE_PATHS entry that
# is a package (holds a package.json) is scanned whole, so its root files
# (next.config.ts) count, and a plain folder (apps, packages) gives its
# subfolders. Build output and installs are never targets: varlock refuses
# node_modules, and .next and dist are generated.
audit_targets() {
  local p sub base
  if [ -n "${AUDIT_PATHS:-}" ]; then
    for p in $AUDIT_PATHS; do echo "$ROOT/$p"; done
    return
  fi
  for p in $CODE_PATHS; do
    [ -d "$ROOT/$p" ] || continue
    if [ -f "$ROOT/$p/package.json" ]; then
      echo "$ROOT/$p"
      continue
    fi
    for sub in "$ROOT/$p"/*/; do
      [ -d "$sub" ] || continue
      base="$(basename "$sub")"
      case "$base" in node_modules | .next | dist) continue ;; esac
      echo "${sub%/}"
    done
  done
}

varlock_audit() {
  local paths="" t rel
  while IFS= read -r t <&3; do
    # Not this skill's own scripts, when a repo vendors them under a scanned path.
    [ "$(cd "$t" && pwd -P)" = "$(cd "$HERE" && pwd -P)" ] && continue
    rel="$(node -e 'console.log(require("path").relative(process.argv[1], process.argv[2]) || ".")' "$ROOT/$APP_DIR" "$t")"
    paths="$paths $rel"
  done 3< <(audit_targets)
  local bin
  bin="$(varlock_bin)" || { out warn varlock-audit - "varlock not installed in the repo yet (fine before PR 1)"; return 0; }
  # shellcheck disable=SC2086
  if (cd "$ROOT/$APP_DIR" && "$bin" audit -p .env.schema $paths >"$tmp/audit" 2>&1); then
    out ok varlock-audit - "schema and code agree across${paths}"
  else
    out fail varlock-audit - "drift between the schema and code: run (cd $APP_DIR && $bin audit -p .env.schema${paths})"
  fi
}
varlock_bin() {
  local b
  for b in "$VARLOCK_BIN" "$ROOT/$APP_DIR/node_modules/.bin/varlock" "$ROOT/node_modules/.bin/varlock"; do
    [ -n "$b" ] && [ -x "$b" ] && { echo "$b"; return 0; }
  done
  return 1
}

# ========== compare ==========

compare_files() { # label-a file-a label-b file-b env
  awk -F'\t' -v a="$1" -v b="$3" -v env="$5" '
    NR == FNR { h[$1] = $2; next }
    { seen[$1] = 1
      if (!($1 in h)) printf "%-12s %-40s %-9s %s\n", "only-in-" b, $1, env, a " vs " b
      else if (h[$1] == $2) printf "%-12s %-40s %-9s %s\n", "same", $1, env, a " vs " b
      else printf "%-12s %-40s %-9s %s\n", "different", $1, env, a " vs " b }
    END { for (n in h) if (!(n in seen)) printf "%-12s %-40s %-9s %s\n", "only-in-" a, n, env, a " vs " b }
  ' "$2" "$4" | sort -k2,2
}

compare() {
  local e
  # 1. Vercel Preview against each custom environment (staging imports from one).
  for e in $(custom_envs); do
    case " $ENVS " in *" staging "*) compare_files preview "$(vercel_hashes preview)" "$e" "$(vercel_hashes "$e")" staging ;; esac
  done
  # 2. Vercel against 1Password, for every op-map.txt line.
  if [ -f "$OP_MAP" ]; then
    local name env ref ve vh oh
    while IFS='|' read -r name env ref <&3; do
      case "$name" in '' | \#*) continue ;; esac
      for e in dev staging prod; do
        [ "$env" = all ] || [ "$env" = "$e" ] || continue
        case " $ENVS " in *" $e "*) ;; *) continue ;; esac
        ve="$(vercel_source "$e")"
        oh="$(op_hash "$name" "$ref")"
        vh="$(hash_of "$(vercel_hashes "$ve")" "$name")"
        if [ -z "$oh" ]; then out fail "$name" "$e" "1Password reference does not resolve"
        elif [ -z "$vh" ]; then out "only-in-op" "$name" "$e" "vercel:$ve hides it or lacks it"
        elif [ "$oh" = "$vh" ]; then out same "$name" "$e" "vercel:$ve vs 1password"
        else out different "$name" "$e" "vercel:$ve vs 1password"; fi
      done
    done 3<"$OP_MAP"
  fi
  # 3. Each Vercel environment against its Infisical environment.
  if [ -n "$INFISICAL_PROJECT_ID" ] && [ -n "$INFISICAL_PROD_PROJECT_ID" ]; then
    for e in $ENVS; do
      if infisical_hashes "$(project_for "$e")" "$e" "$tmp/ih-$e"; then
        grep -v $'\tplaceholder$' "$tmp/ih-$e" >"$tmp/ih-$e.real" || true
        compare_files "vercel:$(vercel_source "$e")" "$(vercel_hashes "$(vercel_source "$e")")" "infisical:$e" "$tmp/ih-$e.real" "$e"
        awk -F'\t' '$2 == "placeholder" { print $1 }' "$tmp/ih-$e" | while read -r n; do out placeholder "$n" "$e" "Infisical holds [SENSITIVE]"; done
      else
        out warn "infisical:$e" "$e" "cannot read yet (before import, or no such environment)"
      fi
    done
  fi
  # 4. Names Vercel hides that op-map.txt cannot fill: fail for prod, warn elsewhere.
  if [ -f "$PLAN" ]; then
    local c_dev c_staging c_prod integ pick req
    while IFS="$(printf '\t')" read -r name c_dev c_staging c_prod integ pick req <&3; do
      for e in $ENVS; do
        case "$(pick_class "$e")" in app-secret | app-public) hidden_unmapped "$name" "$e" || true ;; esac
      done
    done 3< <(plan_rows)
  fi
  echo "compare prints only same / different / only-in-X; nothing was changed"
  finish
}

# ========== import ==========

import_() {
  need_ids
  need_plan
  if case " $ENVS " in *" prod "*) true ;; *) false ;; esac; then
    if [ "$(env_state "$INFISICAL_PROJECT_ID" prod)" != absent ]; then
      out refused "$INFISICAL_PROJECT_SLUG" prod "has a prod environment (or cannot be read): delete it first, so a misdirected prod write fails loudly"
      finish
    fi
  fi
  local e name c_dev c_staging c_prod klass integ pick req project ce ve file existing placeholders ref source verb state vh sh
  for e in $ENVS; do
    project="$(project_for "$e")"
    if ! $dry_run && ! ensure_folder "$project" "$e"; then
      out fail "$(slug_for "$e")$INFISICAL_PATH" "$e" "cannot create the folder: $(grep -E '^(Response Code|Message):' "$tmp/err" 2>/dev/null | tr '\n' ' ')"
      rm -f "$tmp/err"
      continue
    fi
    existing="$(inf "$project" sm secrets export --env="$e" --format=json 2>/dev/null | jq -r '.[] | (.key // .secretKey // empty)' || true)"
    placeholders="$(inf "$project" sm secrets export --env="$e" --format=json 2>/dev/null | jq -r '.[] | select((.value // .secretValue) == "[SENSITIVE]") | (.key // .secretKey // empty)' || true)"
    while IFS="$(printf '\t')" read -r name c_dev c_staging c_prod integ pick req <&3; do
      klass="$(pick_class "$e")"
      case "$klass" in app-secret | app-public) ;; *) continue ;; esac
      ve="$(vercel_source "$e" "$pick")"
      if [ "$e" = staging ] && [ "$pick" = - ] && [ -n "$(custom_envs)" ]; then
        for ce in $(custom_envs); do
          vh="$(hash_of "$(vercel_hashes preview)" "$name")"
          sh="$(hash_of "$(vercel_hashes "$ce")" "$name")"
          if [ -n "$vh" ] && [ -n "$sh" ] && [ "$vh" != "$sh" ]; then
            out conflict "$name" staging "preview and $ce differ: set pick: preview or pick: $ce on its plan row"
            continue 2
          fi
          [ -z "$vh" ] && [ -n "$sh" ] && ve="$ce"
        done
      fi
      file="$(pulled "$ve")"
      state="$(vercel_state "$ve" "$name")"
      ref=""
      if [ "$state" = set ] || [ "$state" = creds ]; then source="vercel:$ve"
      elif ref="$(map_lookup "$name" "$e")"; then source=1password
      elif grep -qx "$name" <<<"$existing" && ! grep -qx "$name" <<<"$placeholders"; then out kept "$name" "$e" "Vercel has no readable value; keeping the one already in Infisical"; continue
      elif [ "$state" = sensitive ]; then out sensitive "$name" "$e" "Vercel hides it: add it to op-map.txt or set it by hand in $(slug_for "$e") / $e"; continue
      else
        if is_required "$e" "$req"; then out missing "$name" "$e" "required, and neither Vercel ($ve) nor op-map.txt has it"; else out no-value "$name" "$e" "optional, no source"; fi
        continue
      fi
      if $dry_run; then out would-set "$name" "$e" "$source"; continue; fi
      verb=create
      grep -qx "$name" <<<"$existing" && verb=update
      local vf="$tmp/value" rc=0
      if [ "$source" = 1password ]; then op read --no-newline "$ref" >"$vf" 2>/dev/null || rc=$?
      else node "$LIB/env-file.mjs" value "$file" "$name" >"$vf" || rc=$?; fi
      [ "$rc" -eq 0 ] && { inf "$project" sm secrets "$verb" --env="$e" "$name=@$vf" >/dev/null 2>"$tmp/err" || rc=$?; }
      rm -f "$vf"
      if [ "$rc" -ne 0 ]; then
        out fail "$name" "$e" "$(grep -E '^(Response Code|Message):' "$tmp/err" 2>/dev/null | tr '\n' ' ')"
      else
        out set "$name" "$e" "$source"
      fi
      rm -f "$tmp/err"
    done 3< <(plan_rows)
  done
  finish
}

# ========== verify ==========

infisical_slug() { # project-id -> slug via the API, under Karel's own login
  local body="$tmp/workspace.json" slug=""
  if [ "$(inf_api "/api/v1/workspace/$1" "$body")" = 200 ]; then
    slug="$(jq -r '.workspace.slug // empty' "$body" 2>/dev/null || true)"
  fi
  rm -f "$body"
  echo "$slug"
}

verify() {
  need_ids
  need_plan
  local e project slug got
  for e in $ENVS; do
    project="$(project_for "$e")"
    slug="$(slug_for "$e")"
    got="$(infisical_slug "$project")"
    if [ -z "$got" ]; then out warn "project:$e" "$e" "slug check skipped (no API answer)"
    elif [ "$got" = "$slug" ]; then out ok "project:$e" "$e" "$project is $slug"
    else out fail "project:$e" "$e" "$project is $got, expected $slug"; fi
  done
  case "$(env_state "$INFISICAL_PROJECT_ID" prod)" in
    absent) out ok "$INFISICAL_PROJECT_SLUG" prod "has no prod environment" ;;
    *) out fail "$INFISICAL_PROJECT_SLUG" prod "has a prod environment: delete it" ;;
  esac
  local name c_dev c_staging c_prod integ pick req klass ve src ref ih
  for e in $ENVS; do
    project="$(project_for "$e")"
    if ! infisical_hashes "$project" "$e" "$tmp/vh-inf-$e" bare; then
      out fail "infisical:$e" "$e" "cannot read $(slug_for "$e") / $e"
      continue
    fi
    while IFS="$(printf '\t')" read -r name c_dev c_staging c_prod integ pick req <&3; do
      klass="$(pick_class "$e")"
      if [ "$klass" = migrate-owner ] && [ "$name" = "$MIGRATE_URL_NAME" ] && [ "$e" != dev ]; then
        if [ -n "$(hash_of "$tmp/vh-inf-$e" "$name")" ]; then out ok "$name" "$e" "present (db-check --env $e tests its role)"
        else out missing "$name" "$e" "the migration job's URL is not in $(slug_for "$e") / $e"; fix "migrate.sh set $name --env $e, with the direct URL of the role that owns the schema"; fi
        continue
      fi
      case "$klass" in app-secret | app-public) ;; *) continue ;; esac
      ih="$(hash_of "$tmp/vh-inf-$e" "$name")"
      if [ -z "$ih" ]; then
        if is_required "$e" "$req"; then out missing "$name" "$e" "required, not in $(slug_for "$e") / $e"; else out absent "$name" "$e" "optional"; fi
        continue
      fi
      [ "$ih" = placeholder ] && { out placeholder "$name" "$e" "holds [SENSITIVE]"; continue; }
      ve="$(vercel_source "$e" "$pick")"
      src="$(hash_of "$(vercel_hashes "$ve")" "$name")"
      if [ -z "$src" ] && ref="$(map_lookup "$name" "$e")"; then src="$(op_hash "$name" "$ref")"; fi
      if [ -z "$src" ]; then hidden_unmapped "$name" "$e" && out ok "$name" "$e" "present (no readable source to compare)"
      elif [ "$src" = "$ih" ]; then out ok "$name" "$e"
      else out mismatch "$name" "$e" "Infisical differs from its source"; fi
    done 3< <(plan_rows)
    varlock_check "$e"
  done
  if case " $ENVS " in *" prod "*) true ;; *) false ;; esac && ! $dry_run; then
    if [ "$failures" -eq 0 ]; then cksum <"$PLAN" >"$(prod_marker)"; else rm -f "$(prod_marker)"; fi
  fi
  finish
}
# Written when verify passes for prod against this exact plan; cleanup checks it.
prod_marker() {
  local p
  if p="$(git -C "$ROOT" rev-parse --git-path secrets-verify-prod-ok 2>/dev/null)"; then
    case "$p" in /*) echo "$p" ;; *) echo "$ROOT/$p" ;; esac
  else
    echo "$HERE/.verify-prod-ok"
  fi
}

# varlock load against exactly what Infisical holds, in a throwaway folder:
# the schema's items and validators, with the plugin and generation lines
# removed, and values injected by `infisical run`. Nothing local (.env.local)
# can fill a gap. Output stays in the temp folder; only names are printed.
varlock_check() { # env
  local e="$1" bin dir="$tmp/varlock-$1" rc=0
  bin="$(varlock_bin)" || { out warn varlock-load "$e" "varlock not installed in the repo; skipped"; return 0; }
  mkdir -p "$dir"
  # What the host itself supplies in this environment (host-kept and
  # per-env-override rows) comes from its Vercel copy, as on a real build.
  local host_names
  host_names="$(plan_rows | awk -F'\t' -v e="$e" '{ c = (e == "dev" ? $2 : e == "staging" ? $3 : $4) } c == "host-kept" || c == "per-env-override" { print $1 }' | tr '\n' ' ')"
  # shellcheck disable=SC2086
  [ -z "$host_names" ] || node "$LIB/env-file.mjs" pick "$(pulled "$(vercel_source "$e")")" $host_names >"$dir/.env"
  awk '
    function parens(line,   o, c) { o = gsub(/\(/, "(", line); c = gsub(/\)/, ")", line); return o - c }
    depth > 0 { depth += parens($0); next }
    /^# *@(plugin|initInfisical|setValuesBulk|generateTsTypes|import)[^A-Za-z]/ { depth = parens($0); if (depth < 0) depth = 0; next }
    { print }
  ' "$ROOT/$SCHEMA" >"$dir/.env.schema"
  inf "$(project_for "$e")" sm run --env="$e" -- env -u NODE_OPTIONS APP_ENV="$(app_env_for "$e")" sh -c "cd '$dir' && '$bin' load" >"$dir/out" 2>&1 || rc=$?
  if [ "$rc" -eq 0 ]; then
    out ok varlock-load "$e" "every required item present and valid"
  else
    local names
    names="$(node "$LIB/scan.mjs" schema "$ROOT/$SCHEMA" | cut -f1 | while read -r n; do if grep -qw "$n" "$dir/out"; then echo "$n"; fi; done | tr '\n' ' ')"
    out fail varlock-load "$e" "failed${names:+ on: $names}"
    # Why, when no item is named (an Infisical or parse error). Error lines
    # only: varlock prints values on its `└` lines, which never pass.
    [ -n "$names" ] || { grep -E '💥|[Ee]rror' "$dir/out" | grep -v '└' | head -5 | sed 's/^/    /' >&2 || true; }
  fi
  rm -rf "$dir"
}

# ========== cleanup ==========

cleanup() {
  need_plan
  local e ve name c_dev c_staging c_prod integ klass list prod_ok=true
  if case " $ENVS " in *" prod "*) true ;; *) false ;; esac; then
    if [ ! -f "$(prod_marker)" ] || [ "$(cat "$(prod_marker)")" != "$(cksum <"$PLAN")" ]; then
      prod_ok=false
    fi
  fi
  for e in $ENVS; do
    if [ "$e" = prod ] && ! $prod_ok; then
      out refused production prod "run verify --env prod until it is green (and smoke on prod) first"
      continue
    fi
    local targets
    if [ "$e" = staging ]; then targets="preview $(custom_envs | tr '\n' ' ')"; else targets="$(vercel_source "$e")"; fi
    for ve in $targets; do
      list="$tmp/rm-$ve"
      : >"$list"
      node "$LIB/env-file.mjs" names "$(pulled "$ve")" | cut -f1 | sort >"$tmp/present-$ve"
      while IFS="$(printf '\t')" read -r name c_dev c_staging c_prod integ _ _ <&3; do
        klass="$(pick_class "$e")"
        case "$klass" in app-secret | app-public | unused) ;; *) continue ;; esac
        [ "$integ" = yes ] && continue
        grep -qx "$name" "$tmp/present-$ve" || continue
        echo "$name" >>"$list"
      done 3< <(plan_rows)
      local count
      count="$(wc -l <"$list" | tr -d ' ')"
      out list "vercel:$ve" "$e" "$count to delete"
      while read -r name; do
        printf '%-12s vercel env rm %s %s --yes\n' "" "$name" "$ve"
      done <"$list"
      if $apply && ! $dry_run && [ "$count" -gt 0 ]; then
        printf 'Delete these %s from Vercel %s? Type %s to confirm: ' "$count" "$ve" "$ve" >/dev/tty
        local answer=""
        read -r answer </dev/tty || true
        if [ "$answer" = "$ve" ]; then
          while read -r name; do
            if (cd "$ROOT/$APP_DIR" && vercel env rm "$name" "$ve" --yes >/dev/null 2>&1); then out deleted "$name" "$e" "vercel:$ve"; else out fail "$name" "$e" "vercel env rm failed"; fi
          done <"$list"
        else
          out skipped "vercel:$ve" "$e" "not confirmed"
        fi
      fi
    done
  done
  # GitHub copies of app values, once CI reads them from Infisical (PR 3).
  # Workflow-only (ci-only) secrets stay in GitHub and are never listed.
  if [ -n "$GH_REPO" ] && case " $ENVS " in *" prod "*) true ;; *) false ;; esac && $prod_ok; then
    gh secret list --repo "$GH_REPO" --json name --jq '.[].name' 2>/dev/null | sort >"$tmp/gh-present" || true
    : >"$tmp/rm-gh"
    while IFS="$(printf '\t')" read -r name c_dev c_staging c_prod _ _ _ <&3; do
      case "$c_dev $c_staging $c_prod" in *app-secret* | *app-public* | *unused*) ;; *) continue ;; esac
      case "$c_dev $c_staging $c_prod" in *ci-only*) continue ;; esac
      grep -qx "$name" "$tmp/gh-present" && echo "$name" >>"$tmp/rm-gh"
    done 3< <(plan_rows)
    out list "github:$GH_REPO" - "$(wc -l <"$tmp/rm-gh" | tr -d ' ') to delete once every workflow that used them reads Infisical (PR 3 merged)"
    while read -r name; do printf '%-12s gh secret delete %s --repo %s\n' "" "$name" "$GH_REPO"; done <"$tmp/rm-gh"
  fi
  finish
}

# ========== add ==========

add() {
  local name public="" required="" a
  for a in $args; do
    case "$a" in
      --public) public=--public ;;
      --required) required=--required ;;
      -*) echo "add: unknown option $a" >&2; exit 2 ;;
      *) name="$a" ;;
    esac
  done
  [ -n "${name:-}" ] || { echo "usage: migrate.sh add NAME [--public] [--required]" >&2; exit 2; }
  node "$LIB/scan.mjs" add "$name" $public $required --schema "$ROOT/$SCHEMA" --env-test "$ROOT/$ENV_TEST" \
    ${E2E_ENV:+--e2e "$ROOT/$E2E_ENV"} ${dry_flag:+"$dry_flag"}
  local s
  for s in $INSTALL_SCRIPTS; do
    [ -f "$ROOT/$s" ] || continue
    if grep -q "$name" "$ROOT/$s"; then out ok "$name" - "$s writes it"
    else out todo "$name" - "$s writes .env.local without it: add it there, and a backfill line for existing VMs"; fi
  done
  if ! $dry_run; then
    if (cd "$ROOT/$APP_DIR" && $CODEGEN_CMD >/dev/null 2>&1); then out ok codegen - "$CODEGEN_CMD"; else out fail codegen - "$CODEGEN_CMD failed; run it in $APP_DIR"; fi
  fi
  echo "Before the PR merges, set the value in every environment, or the next preview build fails:"
  echo "  scripts/secrets/migrate.sh set $name        (asks for each of dev, staging, prod; input hidden)"
  echo "  or in the dashboard: $INFISICAL_PROJECT_SLUG dev and staging, $INFISICAL_PROD_PROJECT_SLUG prod"
  finish
}

# ========== set ==========

# Asks for one value per environment with echo off and writes it straight to
# a private file, so it never sits in a shell variable or the history.
set_() {
  need_ids
  local name="${args# }" e project existing vf="$tmp/value" rc
  name="${name%% *}"
  [ -n "$name" ] || { echo "usage: migrate.sh set NAME [--env ENV]" >&2; exit 2; }
  for e in $ENVS; do
    project="$(project_for "$e")"
    if $dry_run; then out would-set "$name" "$e" "$(slug_for "$e")"; continue; fi
    printf '%s for %s / %s (empty skips): ' "$name" "$(slug_for "$e")" "$e" >/dev/tty
    stty -echo </dev/tty
    head -n 1 </dev/tty | tr -d '\n' >"$vf" || true
    stty echo </dev/tty
    printf '\n' >/dev/tty
    if [ ! -s "$vf" ]; then out skipped "$name" "$e"; rm -f "$vf"; continue; fi
    if ! ensure_folder "$project" "$e"; then out fail "$name" "$e" "cannot create $INFISICAL_PATH"; rm -f "$vf" "$tmp/err"; continue; fi
    existing="$(inf "$project" sm secrets export --env="$e" --format=json 2>/dev/null | jq -r '.[] | (.key // .secretKey // empty)' || true)"
    rc=0
    if grep -qx "$name" <<<"$existing"; then
      inf "$project" sm secrets update --env="$e" "$name=@$vf" >/dev/null 2>&1 || rc=$?
    else
      inf "$project" sm secrets create --env="$e" "$name=@$vf" >/dev/null 2>&1 || rc=$?
    fi
    rm -f "$vf"
    if [ "$rc" -eq 0 ]; then out set "$name" "$e" "$(slug_for "$e")"; else out fail "$name" "$e" "infisical write failed"; fi
  done
  finish
}

# ========== smoke ==========

smoke() {
  local url="${args# }" code body p
  url="${url%% *}"
  [ -n "$url" ] || { echo "usage: migrate.sh smoke https://<deploy> (VERCEL_AUTOMATION_BYPASS_SECRET in the environment for protected previews)" >&2; exit 2; }
  url="${url%/}"
  local hdr="$tmp/bypass"
  if [ -n "${VERCEL_AUTOMATION_BYPASS_SECRET:-}" ]; then
    printf 'x-vercel-protection-bypass: %s\n' "$VERCEL_AUTOMATION_BYPASS_SECRET" >"$hdr"
  else
    : >"$hdr"
  fi
  if $dry_run; then
    for p in $SMOKE_PROVIDERS; do out would-call "POST $SMOKE_SIGN_IN" - "$p"; done
    [ -n "$SMOKE_JWKS" ] && out would-call "GET $SMOKE_JWKS"
    for p in $SMOKE_PATHS; do out would-call "GET $p"; done
    out would-call "vercel logs" - "$SMOKE_LOG_ERRORS"
    finish
    return
  fi
  for p in $SMOKE_PROVIDERS; do
    body="$tmp/body"
    code="$(curl -s -o "$body" -w '%{http_code}' -H @"$hdr" -H 'content-type: application/json' -X POST \
      --data "{\"provider\":\"$p\",\"callbackURL\":\"/\"}" "$url$SMOKE_SIGN_IN" || echo 000)"
    if [ "$code" = 200 ] && jq -e '.url | type == "string" and length > 0' "$body" >/dev/null 2>&1; then out ok "sign-in:$p" - "200 with a URL"
    else out fail "sign-in:$p" - "HTTP $code$([ "$code" = 500 ] && echo ': a sensitive value in the response? values in responses or redirects must be @public')"; fi
  done
  if [ -n "$SMOKE_JWKS" ]; then
    code="$(curl -s -o /dev/null -w '%{http_code}' -H @"$hdr" "$url$SMOKE_JWKS" || echo 000)"
    if [ "$code" = 200 ]; then out ok "GET $SMOKE_JWKS" - 200; else out fail "GET $SMOKE_JWKS" - "HTTP $code"; fi
  fi
  for p in $SMOKE_PATHS; do
    code="$(curl -s -o /dev/null -w '%{http_code}' -H @"$hdr" "$url$p" || echo 000)"
    case "$code" in 200 | 3??) out ok "GET $p" - "$code" ;; *) out fail "GET $p" - "HTTP $code" ;; esac
  done
  rm -f "$tmp/body" "$hdr"
  smoke_logs "$url"
  finish
}

# Counts runtime log lines that match each SMOKE_LOG_ERRORS message. Prints
# the count, never a line: a log line can hold a value.
smoke_logs() { # url
  local host="${1#*://}" dpl pat n logs="$tmp/logs" saved="$IFS"
  dpl="$(vercel_api "/v13/deployments/$host" | jq -r '.id // empty' 2>/dev/null || true)"
  [ "$SMOKE_LOG_WAIT" -gt 0 ] && sleep "$SMOKE_LOG_WAIT"
  set -f
  IFS='|'
  for pat in $SMOKE_LOG_ERRORS; do
    IFS="$saved"
    if (cd "$ROOT/$APP_DIR" && vercel logs --deployment "${dpl:-$1}" --since "$SMOKE_LOG_SINCE" --query "\"$pat\"" --limit 100 --json >"$logs" 2>/dev/null); then
      n="$(grep -cE '"type": *"log"' "$logs" || true)"
      if [ "$n" -gt 0 ]; then
        out fail "logs" - "$n runtime log line(s) say \"$pat\" (last $SMOKE_LOG_SINCE)"
        case "$pat" in
          *JWKS*) fix "the jwks table was encrypted with another BETTER_AUTH_SECRET: see rotation.md, \"Changing which secret an environment gets\"" ;;
          *LEAK*) fix "a sensitive value reached a response or redirect: mark it @public if it is meant to be public, or stop sending it" ;;
        esac
      else
        out ok "logs" - "no \"$pat\" (last $SMOKE_LOG_SINCE)"
      fi
    else
      out warn "logs" - "vercel logs failed (CLI 50+, linked in $APP_DIR?): search the runtime logs for \"$pat\" by hand"
    fi
  done
  IFS="$saved"
  set +f
  rm -f "$logs"
}

# ========== db-check, db-dryrun ==========

db_env() {
  local e
  # shellcheck disable=SC2086
  set -- $only_envs
  e="${1:-}"
  if [ $# -ne 1 ] || { [ "$e" != staging ] && [ "$e" != prod ]; }; then
    echo "usage: migrate.sh $cmd --env prod|staging" >&2
    exit 2
  fi
  echo "$e"
}
# A database URL into $tmp/dburl, read through Infisical's export like the
# other reads (the value goes from the export file to this file, nowhere else).
db_url() { # env [name]
  local json="$tmp/dbexport.json"
  : >"$tmp/dburl"
  inf "$(project_for "$1")" sm secrets export --env="$1" --format=json >"$json" 2>/dev/null || { rm -f "$json"; return 1; }
  jq -j --arg k "${2:-$MIGRATE_URL_NAME}" 'map(select((.key // .secretKey) == $k)) | first | (.value // .secretValue // empty)' "$json" >"$tmp/dburl" 2>/dev/null || true
  rm -f "$json"
  [ -s "$tmp/dburl" ] && ! grep -qx '\[SENSITIVE\]' "$tmp/dburl"
}
url_hash() { node -e 'process.stdout.write(require("crypto").createHash("sha256").update(require("fs").readFileSync(process.argv[1], "utf-8").trim()).digest("hex"))' "$1"; }
init_block() { awk '/^# @initInfisical\(/ { on = 1 } on { print } on && /^# \)/ { exit }' "$1"; }
# The repo wiring around the URL: not in the app schema, read by drizzle's
# config, and the migration job's schema logs in like the app's.
db_wiring() {
  if grep -qE "^$MIGRATE_URL_NAME=" "$ROOT/$SCHEMA" 2>/dev/null; then
    out fail "$MIGRATE_URL_NAME" - "declared in $SCHEMA: every build and runtime would load the schema owner's credential"
    fix "remove it from $SCHEMA, and add @auditIgnoreKeys($MIGRATE_URL_NAME) to the header so varlock audit allows drizzle.config's read"
  else
    out ok "$MIGRATE_URL_NAME" - "not in $SCHEMA"
  fi
  local cfg
  cfg="$(find "$ROOT/$DB_PACKAGE" -maxdepth 1 -name 'drizzle.config.*' 2>/dev/null | head -1)"
  if [ -z "$cfg" ]; then
    out warn drizzle-config - "no drizzle.config.* in $DB_PACKAGE (set DB_PACKAGE)"
  elif grep -q "$MIGRATE_URL_NAME" "$cfg"; then
    out ok drizzle-config - "${cfg#"$ROOT"/} reads $MIGRATE_URL_NAME"
  else
    out warn drizzle-config - "${cfg#"$ROOT"/} does not read $MIGRATE_URL_NAME: drizzle-kit would run as another role"
  fi
  if [ ! -f "$ROOT/$MIGRATE_SCHEMA" ]; then
    out warn migrate-schema - "no $MIGRATE_SCHEMA: the migration job cannot read $MIGRATE_URL_NAME (ci-oidc.md, Migrations)"
  elif [ "$(init_block "$ROOT/$MIGRATE_SCHEMA")" = "$(init_block "$ROOT/$SCHEMA")" ]; then
    out ok migrate-schema - "$MIGRATE_SCHEMA logs in like $SCHEMA"
  else
    out fail migrate-schema - "$MIGRATE_SCHEMA's @initInfisical(...) differs from $SCHEMA's: copy it over"
  fi
}
db_report() { # env db.mjs-output-file [label prefix]
  local status label detail
  while IFS="$(printf '\t')" read -r status label detail <&3; do
    case "$status" in
      fix) fix "$detail" ;;
      ok | warn | fail) out "$status" "db:${3:-}$label" "$1" "$detail" ;;
      *) printf '%-12s %s\n' "" "$status${label:+ $label}${detail:+ $detail}" ;;
    esac
  done 3<"$2"
}

db_check() {
  need_ids
  local e rc=0
  e="$(db_env)"
  db_wiring
  if $dry_run; then out would-call "db.mjs check" "$e" "$DB_PACKAGE"; finish; return; fi
  if ! db_url "$e"; then
    out missing "$MIGRATE_URL_NAME" "$e" "not in $(slug_for "$e") / $e"
    fix "migrate.sh set $MIGRATE_URL_NAME --env $e, with the direct (unpooled) URL of the role that owns the schema"
    finish
    return
  fi
  node "$LIB/db.mjs" check "$ROOT/$DB_PACKAGE" --url-file "$tmp/dburl" --migrations "$MIGRATIONS_DIR" --schemas "$DB_SCHEMAS" >"$tmp/db.out" 2>&1 || rc=$?
  url_hash "$tmp/dburl" >"$tmp/dbhash.migrate"
  rm -f "$tmp/dburl"
  db_report "$e" "$tmp/db.out"
  [ "$rc" -eq 0 ] || grep -q $'^fail\t' "$tmp/db.out" || out fail db:check "$e" "db.mjs exited $rc"
  db_access "$e" app "$APP_URL_NAME"
  db_access "$e" readonly "$READONLY_URL_NAME"
  finish
}
# The app's and the agents' URLs: each logs in as its own role, which owns
# nothing (references/db-roles.md).
db_access() { # env role name
  local rc=0
  if ! db_url "$1" "$3"; then
    if [ "$2" = app ]; then
      out warn "$3" "$1" "not readable from $(slug_for "$1") / $1 (host-kept or Sensitive): check its role by hand"
    else
      out warn "$3" "$1" "not set: agents, MCP and Studio have no read-only URL (references/db-roles.md)"
    fi
    return 0
  fi
  if [ "$(url_hash "$tmp/dburl")" = "$(cat "$tmp/dbhash.migrate" 2>/dev/null)" ]; then
    out fail "$3" "$1" "the same URL as $MIGRATE_URL_NAME: it logs in as the schema owner"
    fix "point $3 at the $2 role (references/db-roles.md)"
  fi
  node "$LIB/db.mjs" check "$ROOT/$DB_PACKAGE" --as "$2" --url-file "$tmp/dburl" --schemas "$DB_SCHEMAS" >"$tmp/db.out" 2>&1 || rc=$?
  rm -f "$tmp/dburl"
  db_report "$1" "$tmp/db.out" "$2:"
  [ "$rc" -eq 0 ] || grep -q $'^fail\t' "$tmp/db.out" || out fail "db:$2:check" "$1" "db.mjs exited $rc"
}

db_dryrun() {
  need_ids
  local e rc=0
  e="$(db_env)"
  if $dry_run; then out would-call "db.mjs migrate --rollback" "$e" "$DB_PACKAGE"; finish; return; fi
  if ! db_url "$e"; then
    out missing "$MIGRATE_URL_NAME" "$e" "not in $(slug_for "$e") / $e"
    fix "migrate.sh set $MIGRATE_URL_NAME --env $e"
    finish
    return
  fi
  node "$LIB/db.mjs" migrate "$ROOT/$DB_PACKAGE" --rollback --url-file "$tmp/dburl" --migrations "$MIGRATIONS_DIR" >"$tmp/db.out" 2>&1 || rc=$?
  rm -f "$tmp/dburl"
  db_report "$e" "$tmp/db.out"
  if [ "$rc" -ne 0 ]; then
    grep -qE $'^(FAIL |fail\t)' "$tmp/db.out" || out fail db:dryrun "$e" "db.mjs exited $rc"
    grep -q '^FAIL ' "$tmp/db.out" && failures=$((failures + 1))
  fi
  finish
}

case "$cmd" in
  doctor) doctor ;;
  db-check) db_check ;;
  db-dryrun) db_dryrun ;;
  inventory) inventory ;;
  compare) compare ;;
  import) import_ ;;
  verify) verify ;;
  set) set_ ;;
  cleanup) cleanup ;;
  add) add ;;
  smoke) smoke ;;
  *) usage; exit 2 ;;
esac
