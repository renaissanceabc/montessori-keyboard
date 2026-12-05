#!/usr/bin/env bash
# DRAFT, NEVER EXECUTED. Written on Linux from the repo's own commands (apps/ios/package.json,
# .github/workflows/ios.yml). Prove it on a Mac before trusting it; see ../SKILL.md.
#
# verify-ios control: build, launch, doctor, shot, stop for the Montessori Keyboard app on a
# simulator this script creates for the run, so it never drives one someone else is using.
#
#   ios.sh launch [--device "iPhone 17"] [--no-build]   build, create + boot a run simulator, install
#   ios.sh doctor                                        read-only checks
#   ios.sh open <screen> [padText] [-- extra args]       relaunch the app on one debug screen
#   ios.sh open-flow [-- extra args]                     relaunch into the real flow (setup or gate)
#   ios.sh shot <name>                                   simulator screenshot into the evidence folder
#   ios.sh look light|dark                               set the simulator's appearance
#   ios.sh ui [describe|tap-label <label>|tap <x> <y>|hold-label <label> [s]|text <text>]   needs idb
#   ios.sh env                                           print SIM, RUN_ID, EVIDENCE for eval
#   ios.sh stop                                          shut down and delete the run simulator; evidence stays
set -euo pipefail
# macOS ships bash 3.2: no associative arrays, and "$@" with no arguments trips set -u, hence ${@+"$@"}.

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(git -C "$HERE" rev-parse --show-toplevel)"
IOS="$ROOT/apps/ios"
BUNDLE="com.renaissance.montessorikeyboard"
BASE="${VERIFY_IOS_HOME:-/tmp/verify-ios}"
KEY="$(printf %s "$ROOT" | shasum | cut -c1-10)"
STATE="$BASE/state/$KEY"
STATE_FILE="$STATE/instance.env"
SCREENS="welcome setup choose tryit gate settings pad strip numbers guide about"

say() { printf '%s\n' "$*"; }
die() { printf 'verify-ios: %s\n' "$*" >&2; exit 1; }

load_state() {
  [[ -f "$STATE_FILE" ]] || die "no run simulator for $ROOT (run: ios.sh launch)"
  # shellcheck disable=SC1090
  source "$STATE_FILE"
}

app_path() {
  find "$IOS/build/Build/Products" -name 'MontessoriKeyboard.app' -path '*iphonesimulator*' 2>/dev/null | head -1
}

newest_runtime() {
  xcrun simctl list runtimes available -j | python3 -c '
import json, sys
rts = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]]
rts.sort(key=lambda r: [int(x) for x in r["version"].split(".")])
print(rts[-1]["identifier"] if rts else "")'
}

cmd_launch() {
  local device="iPhone 17" build=1
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --device) device="$2"; shift 2 ;;
      --no-build) build=0; shift ;;
      *) die "unknown launch option $1" ;;
    esac
  done
  [[ "$(uname)" == Darwin ]] || die "needs macOS with Xcode 26; in a cloud session read the iOS workflow run on the pull request instead"
  if [[ -f "$STATE_FILE" ]]; then
    load_state
    die "run simulator $SIM ($RUN_ID) already exists for this checkout. Drive it, or run ios.sh stop first."
  fi
  mkdir -p "$STATE"

  if [[ $build == 1 ]]; then
    say "generating and building for the simulator (as .github/workflows/ios.yml does) ..."
    (cd "$IOS" && tuist generate --no-open) > "$STATE/build.log" 2>&1 || { tail -40 "$STATE/build.log"; die "tuist generate failed"; }
    (cd "$IOS" && xcodebuild build \
      -workspace MontessoriKeyboard.xcworkspace \
      -scheme MontessoriKeyboard \
      -destination "generic/platform=iOS Simulator" \
      -derivedDataPath build \
      CODE_SIGNING_ALLOWED=NO) >> "$STATE/build.log" 2>&1 \
      || { grep -E "error:" "$STATE/build.log" | sort -u | head -40; die "xcodebuild failed; log at $STATE/build.log"; }
  fi
  local app
  app="$(app_path)"
  [[ -n "$app" ]] || die "no MontessoriKeyboard.app under apps/ios/build: run without --no-build"

  local run_id="${RUN_ID:-$(date -u +%Y%m%d-%H%M%S)}"
  local runtime sim
  runtime="$(newest_runtime)"
  [[ -n "$runtime" ]] || die "no iOS simulator runtime installed (Xcode > Settings > Components)"
  sim="$(xcrun simctl create "verify-ios-$run_id" "$device" "$runtime")"
  local evidence="$BASE/evidence/$run_id"
  mkdir -p "$evidence"
  cat > "$STATE_FILE" <<EOF
SIM=$sim
RUN_ID=$run_id
EVIDENCE=$evidence
APP=$app
DEVICE="$device"
RUNTIME=$runtime
HEAD=$(git -C "$ROOT" rev-parse HEAD)
EOF

  xcrun simctl boot "$sim"
  xcrun simctl bootstatus "$sim" -b
  xcrun simctl status_bar "$sim" override --time 9:41 --batteryState charged --batteryLevel 100 || true
  xcrun simctl install "$sim" "$app"
  open -a Simulator --args -CurrentDeviceUDID "$sim" || true
  say "READY sim=$sim device=\"$device\" run=$run_id evidence=$evidence"
}

cmd_doctor() {
  local fail=0
  check() { printf '%-4s %s\n' "$1" "$2"; [[ "$1" == FAIL ]] && fail=1; return 0; }
  if [[ ! -f "$STATE_FILE" ]]; then check FAIL "no run simulator for $ROOT. Run ios.sh launch."; exit 1; fi
  load_state
  check PASS "checkout $ROOT, run $RUN_ID, evidence $EVIDENCE"
  if xcrun simctl list devices -j | grep -q "\"$SIM\""; then check PASS "run simulator $SIM exists"; else check FAIL "run simulator $SIM is gone"; fi
  if xcrun simctl list devices booted | grep -q "$SIM"; then check PASS "booted"; else check FAIL "not booted"; fi
  if xcrun simctl get_app_container "$SIM" "$BUNDLE" app >/dev/null 2>&1; then check PASS "$BUNDLE installed"; else check FAIL "$BUNDLE not installed"; fi
  if xcrun simctl listapps "$SIM" 2>/dev/null | grep -q "$BUNDLE.keyboard"; then
    check PASS "keyboard extension $BUNDLE.keyboard is in the installed app"
  else
    check WARN "could not see $BUNDLE.keyboard in listapps; check the app's PlugIns folder"
  fi
  if [[ "$(git -C "$ROOT" rev-parse HEAD)" == "$HEAD" && -z "$(git -C "$ROOT" status --porcelain -- apps/ios)" ]]; then
    check PASS "apps/ios unchanged since launch"
  else
    check WARN "apps/ios changed since launch: ios.sh stop, then ios.sh launch to verify the new code"
  fi
  if command -v idb >/dev/null 2>&1; then check PASS "idb present for taps"; else check WARN "idb missing: screenshots only, no taps (see SKILL.md Drive)"; fi
  exit "$fail"
}

relaunch() {
  xcrun simctl terminate "$SIM" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$SIM" "$BUNDLE" "$@" > /dev/null
}

cmd_open() {
  load_state
  local screen="${1:-}"; shift || true
  [[ " $SCREENS " == *" $screen "* ]] || die "screen must be one of: $SCREENS"
  local pad=""
  if [[ $# -gt 0 && "$1" != "--" ]]; then pad="$1"; shift; fi
  [[ "${1:-}" == "--" ]] && shift
  relaunch -screen "$screen" -padText "$pad" ${@+"$@"}
  sleep 3
  say "opened -screen $screen${pad:+ -padText \"$pad\"}"
}

cmd_open_flow() {
  load_state
  [[ "${1:-}" == "--" ]] && shift
  relaunch ${@+"$@"}
  sleep 3
  say "opened the app's own flow ${*:-}"
}

cmd_shot() {
  load_state
  local name="${1:?shot needs a name}"
  xcrun simctl io "$SIM" screenshot "$EVIDENCE/$name.png" > /dev/null
  say "$EVIDENCE/$name.png"
}

cmd_look() {
  load_state
  xcrun simctl ui "$SIM" appearance "${1:?light or dark}"
}

cmd_ui() {
  load_state
  command -v idb >/dev/null 2>&1 || die "idb is not installed (brew install facebook/fb/idb-companion; pipx install fb-idb)"
  local verb="${1:-describe}"; shift || true
  case "$verb" in
    describe)
      idb ui describe-all --udid "$SIM" | tee "$EVIDENCE/ui-$(date +%H%M%S).json" ;;
    tap) idb ui tap --udid "$SIM" "$1" "$2" ;;
    tap-label|hold-label)
      local label="$1" hold="${2:-0.8}" point
      point="$(idb ui describe-all --udid "$SIM" | python3 -c '
import json, sys
label = sys.argv[1]
for e in json.load(sys.stdin):
    if e.get("AXLabel") == label:
        f = e["frame"]; print(f["x"] + f["width"] / 2, f["y"] + f["height"] / 2); break
' "$label")"
      [[ -n "$point" ]] || die "no element labeled \"$label\" on screen"
      # shellcheck disable=SC2086
      if [[ "$verb" == tap-label ]]; then idb ui tap --udid "$SIM" $point; else idb ui tap --udid "$SIM" --duration "$hold" $point; fi ;;
    text) idb ui text --udid "$SIM" "$1" ;;
    *) die "ui verbs: describe, tap <x> <y>, tap-label <label>, hold-label <label> [seconds], text <text>" ;;
  esac
}

cmd_env() {
  load_state
  printf 'SIM=%q\nRUN_ID=%q\nEVIDENCE=%q\n' "$SIM" "$RUN_ID" "$EVIDENCE"
}

cmd_stop() {
  if [[ ! -f "$STATE_FILE" ]]; then say "nothing to stop for $ROOT"; return 0; fi
  load_state
  # Only the simulator this run created, by its UDID; never `simctl shutdown all`.
  xcrun simctl shutdown "$SIM" 2>/dev/null || true
  xcrun simctl delete "$SIM" 2>/dev/null || true
  rm -rf "$STATE"
  say "deleted run simulator $SIM"
  say "evidence kept: $EVIDENCE ($(find "$EVIDENCE" -type f | wc -l | tr -d ' ') files)"
}

case "${1:-}" in
  launch) shift; cmd_launch "$@" ;;
  doctor) cmd_doctor ;;
  open) shift; cmd_open "$@" ;;
  open-flow) shift; cmd_open_flow "$@" ;;
  shot) shift; cmd_shot "$@" ;;
  look) shift; cmd_look "$@" ;;
  ui) shift; cmd_ui "$@" ;;
  env) cmd_env ;;
  stop) cmd_stop ;;
  *) sed -n '2,20p' "$0"; exit 2 ;;
esac
