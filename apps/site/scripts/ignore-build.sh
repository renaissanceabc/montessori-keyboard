#!/bin/sh
# Vercel runs this from apps/site before install. Only exit 0 to skip a preview.
[ "$VERCEL_ENV" = preview ] && [ "${VERCEL_TARGET_ENV:-preview}" = preview ] || exit 1
case "$VERCEL_GIT_COMMIT_REF" in
  ''|main|production|staging|release*) exit 1 ;;
esac

# The last successful deployment can span many pushes. Never guess a first base.
base=$VERCEL_GIT_PREVIOUS_SHA
case "$base" in
  *[!0-9a-f]*) exit 1 ;;
esac
[ "${#base}" = 40 ] || exit 1
head=$(git rev-parse --verify HEAD) || exit 1
[ "$head" = "$VERCEL_GIT_COMMIT_SHA" ] && [ "$head" != "$base" ] || exit 1
git merge-base --is-ancestor "$base" "$head" || exit 1

# Inspect both sides of moves. Git quotes unusual names (including newlines),
# which fall outside the list. Keep the diff status separate from the loop.
paths=$(git diff --no-relative --name-only --no-renames --ignore-submodules=none "$base" "$head" --) || exit 1
while IFS= read -r path; do
  case "$path" in
    */migrations/*) exit 1 ;;
    apps/ios/Sources/*.swift|apps/ios/Tests/*.swift|apps/ios/Project.swift|apps/ios/Sources/*/Info.plist) ;;
    .github/workflows/*.yml|.release-please-manifest.json|release-please-config.json) ;;
    README.md|apps/ios/README.md|docs/*.md) ;;
    *) exit 1 ;;
  esac
done <<PATHS
$paths
PATHS
echo "Only non-site files changed since $base. Skipping preview."
exit 0
