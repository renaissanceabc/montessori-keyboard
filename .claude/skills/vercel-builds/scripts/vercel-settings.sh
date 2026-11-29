#!/usr/bin/env bash
# Prints the build settings of each Vercel project that the Vercel connector
# does not return: Root Directory, the "skip unaffected projects" toggle, a
# dashboard Ignored Build Step, and the build and install commands.
#
#   bash vercel-settings.sh <team-slug> <project> [<project> ...]
#
# Karel runs this, signed in to the Vercel CLI. It reads, never writes, and
# jq keeps only the fields below, so no environment variable or token reaches
# the output. Paste the output back into the thread.
set -euo pipefail

if [ "$#" -lt 2 ]; then
  echo "usage: bash vercel-settings.sh <team-slug> <project> [<project> ...]" >&2
  exit 2
fi
command -v jq >/dev/null || { echo "needs jq" >&2; exit 2; }
command -v vercel >/dev/null || { echo "needs the Vercel CLI (npm i -g vercel), signed in" >&2; exit 2; }

team="$1"
shift
for project in "$@"; do
  vercel api "/v9/projects/${project}?slug=${team}" --raw 2>/dev/null | jq -c '{
    name,
    framework,
    rootDirectory,
    skipUnaffected: .enableAffectedProjectsDeployments,
    filesOutsideRoot: .sourceFilesOutsideRootDirectory,
    dashboardIgnoreStep: .commandForIgnoringBuildStep,
    buildCommand,
    installCommand,
    nodeVersion,
    buildMachine: .resourceConfig.buildMachineType
  }' || echo "{\"name\":\"${project}\",\"error\":\"could not read\"}"
done
