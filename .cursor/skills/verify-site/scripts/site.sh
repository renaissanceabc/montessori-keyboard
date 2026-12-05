#!/usr/bin/env bash
# verify-site control: launch, doctor, drive, stop for the Montessori Keyboard website.
#
#   site.sh launch [--port 4320] [--no-build]   build apps/site/out and serve it
#   site.sh doctor                              read-only: is this instance worth driving?
#   site.sh drive --name <journey> [opts] -- <step>...   drive it with Playwright (drive.mjs)
#   site.sh env                                 print URL, RUN_ID, EVIDENCE for eval
#   site.sh stop                                stop what launch started; evidence stays
#
# State lives in /tmp/verify-site/state/<checkout key>/ (one instance per checkout).
# Evidence lives in /tmp/verify-site/evidence/<run id>/ and is never removed by stop.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(git -C "$HERE" rev-parse --show-toplevel)"
SITE="$ROOT/apps/site"
OUT="$SITE/out"
BASE="${VERIFY_SITE_HOME:-/tmp/verify-site}"
KEY="$(printf %s "$ROOT" | sha1sum | cut -c1-10)"
STATE="$BASE/state/$KEY"
STATE_FILE="$STATE/instance.env"
# What the last build in this checkout was made from; outlives stop so --no-build can check it.
BUILT_FROM="$BASE/builds/$KEY.fingerprint"

say() { printf '%s\n' "$*"; }
die() { printf 'verify-site: %s\n' "$*" >&2; exit 1; }

load_state() {
  [[ -f "$STATE_FILE" ]] || die "no instance for $ROOT (run: site.sh launch)"
  # shellcheck disable=SC1090
  source "$STATE_FILE"
}

# Our server and only ours: the pid is alive and its command line names serve.mjs and our out/.
pid_is_ours() {
  local pid="$1"
  [[ -r "/proc/$pid/cmdline" ]] || return 1
  local cmd
  cmd="$(tr '\0' ' ' < "/proc/$pid/cmdline")"
  [[ "$cmd" == *"serve.mjs"* && "$cmd" == *"$OUT"* ]]
}

port_busy() {
  node -e 'const s=require("net").createServer();s.once("error",()=>process.exit(0));s.listen(+process.argv[1],"127.0.0.1",()=>s.close(()=>process.exit(1)))' "$1"
}

site_fingerprint() {
  # HEAD plus any uncommitted change under apps/site: what the build was made from.
  { git -C "$ROOT" rev-parse HEAD; git -C "$ROOT" diff HEAD -- apps/site; git -C "$ROOT" status --porcelain -- apps/site; } | sha1sum | cut -c1-12
}

build_id() {
  find "$OUT/_next" -mindepth 1 -maxdepth 1 -type d ! -name static -printf '%f\n' 2>/dev/null | head -1
}

cmd_launch() {
  local port=4320 build=1
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --port) port="$2"; shift 2 ;;
      --no-build) build=0; shift ;;
      *) die "unknown launch option $1" ;;
    esac
  done

  if [[ -f "$STATE_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$STATE_FILE"
    if pid_is_ours "$PID"; then
      die "an instance from this checkout is already up at $URL (pid $PID). Drive it, or run site.sh stop first."
    fi
    say "removing stale state from a dead instance (pid $PID)"
    rm -rf "$STATE"
  fi

  if port_busy "$port"; then
    die "port $port is taken by something this skill did not start. Pick another: site.sh launch --port <n>"
  fi

  mkdir -p "$STATE"
  if [[ $build == 1 ]]; then
    say "building the static export (bun run --cwd apps/site build) ..."
    local fp
    fp="$(site_fingerprint)"
    bun run --cwd "$SITE" build > "$STATE/build.log" 2>&1 || { tail -40 "$STATE/build.log"; rm -rf "$STATE"; die "build failed (log above)"; }
    mkdir -p "$(dirname "$BUILT_FROM")"
    echo "$fp" > "$BUILT_FROM"
  fi
  [[ -f "$OUT/index.html" ]] || die "no $OUT/index.html: run without --no-build"

  local run_id="${RUN_ID:-$(date -u +%Y%m%d-%H%M%S)}"
  local evidence="$BASE/evidence/$run_id"
  mkdir -p "$evidence"

  nohup node "$HERE/serve.mjs" --root "$OUT" --port "$port" --vercel "$SITE/vercel.json" > "$STATE/serve.log" 2>&1 &
  local pid=$!

  cat > "$STATE_FILE" <<EOF
PID=$pid
PORT=$port
URL=http://127.0.0.1:$port
RUN_ID=$run_id
EVIDENCE=$evidence
OUT=$OUT
BUILD_ID=$(build_id)
FINGERPRINT=$(cat "$BUILT_FROM" 2>/dev/null || echo unknown)
STARTED=$(date -u +%FT%TZ)
EOF

  # Ready means the page a user lands on is served by our process from our build, not just an open port.
  local i
  for i in $(seq 1 50); do
    if curl -fsS -o /dev/null -D "$STATE/ready.headers" "http://127.0.0.1:$port/" 2>/dev/null \
      && grep -qi "x-verify-site-build: $(build_id)" "$STATE/ready.headers"; then
      say "READY url=http://127.0.0.1:$port run=$run_id evidence=$evidence pid=$pid"
      return 0
    fi
    pid_is_ours "$pid" || { cat "$STATE/serve.log"; rm -rf "$STATE"; die "server exited during startup"; }
    sleep 0.2
  done
  kill "$pid" 2>/dev/null || true
  rm -rf "$STATE"
  die "server did not become ready on port $port"
}

cmd_doctor() {
  local fail=0
  check() { # check <PASS|FAIL|WARN> <message>
    printf '%-4s %s\n' "$1" "$2"
    [[ "$1" == FAIL ]] && fail=1
    return 0
  }

  if [[ ! -f "$STATE_FILE" ]]; then
    check FAIL "no instance for this checkout ($ROOT). Run site.sh launch."
    exit 1
  fi
  load_state
  check PASS "checkout $ROOT, run $RUN_ID, evidence $EVIDENCE"

  if pid_is_ours "$PID"; then check PASS "server pid $PID is ours (serve.mjs on $OUT)"; else check FAIL "server pid $PID is gone or not ours"; fi

  local headers
  headers="$(curl -fsS -o /dev/null -D - "$URL/" 2>/dev/null || true)"
  if grep -qi "x-verify-site-root: $OUT" <<<"$headers"; then
    check PASS "$URL answers from our out/ dir"
  else
    check FAIL "$URL does not answer from $OUT (another process owns port $PORT?)"
  fi

  local served
  served="$(grep -i 'x-verify-site-build:' <<<"$headers" | awk '{print $2}' | tr -d '\r')"
  if [[ -n "$served" && "$served" == "$BUILD_ID" && "$BUILD_ID" == "$(build_id)" ]]; then
    check PASS "serving build $BUILD_ID"
  else
    check FAIL "build mismatch: served '$served', launched '$BUILD_ID', on disk '$(build_id)'"
  fi

  if [[ "$(site_fingerprint)" == "$FINGERPRINT" ]]; then
    check PASS "apps/site unchanged since the build"
  else
    check WARN "apps/site changed since the build, or the build predates this skill: site.sh stop, then site.sh launch (with the build)"
  fi

  if grep -qi "content-security-policy: default-src 'self'" <<<"$headers"; then
    check PASS "vercel.json headers applied (CSP default-src 'self')"
  else
    check FAIL "CSP header missing: serve.mjs did not apply apps/site/vercel.json"
  fi

  local path code
  for path in / /install /features /privacy /faq /terms /credits; do
    code="$(curl -s -o /dev/null -w '%{http_code}' "$URL$path")"
    [[ "$code" == 200 ]] && check PASS "GET $path 200" || check FAIL "GET $path $code"
  done

  if node -e 'require("playwright").chromium.launch().then(b=>b.close())' >/dev/null 2>&1; then
    check PASS "Playwright chromium launches"
  else
    check FAIL "Playwright cannot launch chromium (require('playwright') must resolve; do not run playwright install in a cloud session)"
  fi

  exit "$fail"
}

cmd_drive() {
  load_state
  pid_is_ours "$PID" || die "instance pid $PID is not running. Run site.sh doctor."
  VERIFY_SITE_URL="$URL" VERIFY_SITE_EVIDENCE="$EVIDENCE" node "$HERE/drive.mjs" "$@"
}

cmd_env() {
  load_state
  printf 'URL=%q\nRUN_ID=%q\nEVIDENCE=%q\n' "$URL" "$RUN_ID" "$EVIDENCE"
}

cmd_stop() {
  if [[ ! -f "$STATE_FILE" ]]; then
    say "nothing to stop for $ROOT"
    return 0
  fi
  load_state
  if pid_is_ours "$PID"; then
    kill "$PID"
    for _ in $(seq 1 25); do pid_is_ours "$PID" || break; sleep 0.2; done
    pid_is_ours "$PID" && die "pid $PID did not exit; state kept at $STATE"
    say "stopped pid $PID ($URL)"
  else
    say "pid $PID already gone; not killing anything else"
  fi
  rm -rf "$STATE"
  if [[ -d "$EVIDENCE" ]]; then
    say "evidence kept: $EVIDENCE ($(find "$EVIDENCE" -type f | wc -l) files)"
  else
    say "no evidence was written for run $RUN_ID"
  fi
}

case "${1:-}" in
  launch) shift; cmd_launch "$@" ;;
  doctor) shift; cmd_doctor ;;
  drive) shift; cmd_drive "$@" ;;
  env) cmd_env ;;
  stop) cmd_stop ;;
  *) sed -n '2,12p' "$0"; exit 2 ;;
esac
