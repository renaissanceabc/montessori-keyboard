#!/usr/bin/env bash
# devkit@v1 managed. Edit in renaissanceabc/devkit.
# Title check, closing-ticket check, and the auto-merge gate.
# gh is required for the full run.
# `policy.sh title` checks TITLE and TITLE_MAX only.
# `policy.sh closing` checks the closing line only.
#
# Closing line reads these pull_request fields:
#   BODY         pull_request.body
#   HEAD_REF     pull_request.head.ref
#   ACTUAL_BASE  pull_request.base.ref
#   PR_AUTHOR    pull_request.user.login
# A closing line is case-insensitive "fixes|closes|resolves KEY-123",
# or "part of KEY-123" when the ticket stays open across pull requests.
# Promotions are exempt: head develop into base staging, head staging into base main.
# Weekly Saturday Mornings media-fix PRs are exempt (no Linear ticket by design): head media/weekly-* into base develop only.
# Bot authors, exempt because those PRs have no Linear ticket:
#   dependabot[bot] — GitHub Dependabot.
#   release-please[bot] — the official release-please GitHub App.
#   ren-releaser[bot] — the Release App (id 344424787) this org's
#     release-please-action authenticates as. The same login opens devkit sync
#     and upstream PRs. Its git commits may still say renaissance-release[bot],
#     the App's old name, so that login stays exempt too.
# A head ref release-please--* is also exempt, so a release PR still passes
# when the workflow falls back to github.token and the author is github-actions[bot].
set -euo pipefail

dir="$(cd "$(dirname "$0")" && pwd)"

check_title() {
  local pattern='^(feat|fix|perf|revert|refactor|docs|style|test|build|ci|chore)(\([a-z0-9-]+\))?!?: [^ ].+$'
  if ! [[ "${TITLE}" =~ $pattern ]]; then
    echo "PR title must be a Conventional Commit." >&2
    echo "Allowed types: feat, fix, perf, revert, refactor, docs, style, test, build, ci, chore." >&2
    return 1
  fi
  if [ "${TITLE_MAX:-0}" -gt 0 ] && [ "${#TITLE}" -gt "$TITLE_MAX" ]; then
    case "${HEAD_REF:-}" in
      dependabot/*) return 0 ;;
    esac
    echo "Title is ${#TITLE} characters. The cap is ${TITLE_MAX}." >&2
    return 1
  fi
}

has_closing_ref() {
  local body="$1"
  local closing='(fixes|closes|resolves)[[:space:]]+[a-z]+-[0-9]+'
  local part_of='part[[:space:]]+of[[:space:]]+[a-z]+-[0-9]+'
  [ -n "$body" ] || return 1
  (
    shopt -s nocasematch
    [[ "$body" =~ $closing || "$body" =~ $part_of ]]
  )
}

is_exempt() {
  case "${HEAD_REF:-}:${ACTUAL_BASE:-}" in
    develop:staging|staging:main|media/weekly-*:develop) return 0 ;;
  esac
  case "${HEAD_REF:-}" in
    release-please--*) return 0 ;;
  esac
  case "${PR_AUTHOR:-}" in
    'dependabot[bot]'|'release-please[bot]'|'ren-releaser[bot]'|'renaissance-release[bot]') return 0 ;;
  esac
  return 1
}

check_closing() {
  if is_exempt; then
    return 0
  fi
  if has_closing_ref "${BODY:-}"; then
    return 0
  fi
  echo "PR body needs a closing line: Fixes ENG-xxxx, Closes ENG-xxxx, Resolves ENG-xxxx, or Part of ENG-xxxx." >&2
  echo "Refs and a ticket URL do not count." >&2
  return 1
}

if [ "${1:-}" = "title" ]; then
  check_title
  exit
fi

if [ "${1:-}" = "closing" ]; then
  check_closing
  exit
fi

: "${GH_TOKEN:?GH_TOKEN is required}"
: "${GH_REPO:?GH_REPO is required}"
: "${PR:?PR is required}"
: "${TITLE:?TITLE is required}"
: "${BASE:?BASE is required}"
: "${ACTUAL_BASE:?ACTUAL_BASE is required}"

export GH_TOKEN

if [ "$ACTUAL_BASE" != "$BASE" ]; then
  echo "Base is $ACTUAL_BASE, gate is for $BASE."
  exit 0
fi

disable_auto() {
  local err state
  if err="$(gh pr merge "$PR" --repo "$GH_REPO" --disable-auto 2>&1 >/dev/null)"; then
    return 0
  fi
  # gh --jq prints nothing for null, so ask for a boolean instead.
  if ! armed="$(gh pr view "$PR" --repo "$GH_REPO" --json autoMergeRequest --jq '.autoMergeRequest != null')"; then
    echo "Could not disable auto-merge on #$PR." >&2
    printf '%s\n' "$err" >&2
    return 1
  fi
  if [ "$armed" = "false" ]; then
    return 0
  fi
  echo "Could not disable auto-merge on #$PR. It is still armed." >&2
  printf '%s\n' "$err" >&2
  return 1
}

api_hold() {
  echo "$1" >&2
  disable_auto || exit 1
  exit 1
}

if ! check_closing; then
  disable_auto || exit 1
  exit 1
fi

if [ "${DRAFT:-false}" = "true" ]; then
  disable_auto || exit 1
  echo "Draft. Auto-merge stays off."
  exit 0
fi

if ! check_title; then
  disable_auto || exit 1
  exit 1
fi

# Build the diff from the paginated files API, not `gh pr diff`.
# GitHub refuses a diff over 300 files or 20,000 lines, and the files API has
# neither cap. It lists at most 3,000 files and drops the patch of a very large
# file, so both of those hold auto-merge below instead of passing silently.
incomplete=""
if [ -z "${DIFF_FILE:-}" ]; then
  DIFF_FILE="$(mktemp)"
  if ! gh api --paginate "repos/$GH_REPO/pulls/$PR/files?per_page=100" --jq '.[] |
    "diff --git a/\(.previous_filename // .filename) b/\(.filename)",
    "--- a/\(.previous_filename // .filename)",
    "+++ b/\(.filename)",
    (if .patch == null then "# patch-missing: \(.filename)" else .patch end)' >"$DIFF_FILE"; then
    api_hold "Files API failed for #$PR. Auto-merge stays off."
  fi
  listed="$(grep -c '^diff --git ' "$DIFF_FILE" || true)"
  if [ -z "${CHANGED_FILES:-}" ]; then
    if ! CHANGED_FILES="$(gh pr view "$PR" --repo "$GH_REPO" --json changedFiles --jq '.changedFiles')"; then
      api_hold "Files API failed for #$PR. Auto-merge stays off."
    fi
  fi
  if [ "${listed:-0}" -lt "${CHANGED_FILES:-0}" ]; then
    incomplete="file list incomplete (${listed} of ${CHANGED_FILES} files)"
  fi
  missing="$(sed -n 's/^# patch-missing: //p' "$DIFF_FILE" | grep -E '(^|/)(package\.json|Package\.swift|Project\.swift)$' | head -5 | paste -sd, - || true)"
  if [ -z "$incomplete" ] && [ -n "$missing" ]; then
    incomplete="no patch for ${missing}, so major bumps cannot be checked"
  fi
fi

if [ -z "${PR_LABELS+x}" ]; then
  if ! PR_LABELS="$(gh pr view "$PR" --repo "$GH_REPO" --json labels --jq '.labels[].name')"; then
    api_hold "Labels API failed for #$PR. Auto-merge stays off."
  fi
fi
export PR_LABELS
export EXTRA_PATHS="${EXTRA_PATHS:-}"

output="$(bash "$dir/guard.sh" "$DIFF_FILE")"
guard="$(printf '%s\n' "$output" | sed -n 's/^guard=//p' | head -1)"
reason="$(printf '%s\n' "$output" | sed -n 's/^reason=//p' | head -1)"
printf '%s\n' "$output"

if [ "$guard" != "skip" ] && [ -n "$incomplete" ]; then
  guard="skip"
  reason="$incomplete"
fi

if [ "$guard" = "skip" ]; then
  disable_auto || exit 1
  case "$reason" in
    "guarded paths:"*)
      if ! printf '%s\n' "$PR_LABELS" | grep -Fxq 'needs-human'; then
        if ! gh label list --repo "$GH_REPO" --json name --jq '.[].name' | grep -Fxq 'needs-human'; then
          gh label create needs-human --repo "$GH_REPO" \
            --description "A human merges this. Auto-merge stays off." \
            --color B60205 >/dev/null || true
        fi
        gh pr edit "$PR" --repo "$GH_REPO" --add-label needs-human >/dev/null
      fi
      ;;
  esac
  echo "Auto-merge stays off: $reason"
  exit 0
fi

if [ "${FORK:-false}" = "true" ]; then
  echo "Fork PR. Auto-merge stays off."
  exit 0
fi

events=""
if ! events="$(gh api --paginate "repos/$GH_REPO/issues/$PR/timeline" --jq '.[] | select(.event == "auto_merge_enabled" or .event == "auto_merge_disabled" or .event == "auto_squash_enabled" or .event == "auto_rebase_enabled") | .event')"; then
  api_hold "Auto-merge history API failed for #$PR. Auto-merge stays off."
fi
last=""
while IFS= read -r line; do
  line="${line#\"}"
  line="${line%\"}"
  [ -n "$line" ] && last="$line"
done <<<"$events"
if [ "$last" = "auto_merge_disabled" ] && [ "${AUTO_MERGE_OPT_IN:-}" != "true" ]; then
  echo "Auto-merge stays off: disabled earlier. Set AUTO_MERGE_OPT_IN=true to arm again."
  exit 0
fi

if gh pr merge "$PR" --repo "$GH_REPO" --squash --auto; then
  echo "Auto-merge (squash) enabled on #$PR"
  exit 0
fi

echo "Could not enable auto-merge on #$PR (allow_auto_merge off, or not mergeable yet)."
exit 0
