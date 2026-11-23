#!/usr/bin/env bash
# E6 checksum inventory (glance pass §9): prints a Markdown block for the
# CHANGELOG entry of a TestFlight build.
#   1. SHA-256 of every Swift source file and every Rust file in core/ and ffi/
#   2. the confirmed diary writer/builder files (starting point: files that
#      call `store.append(`; review new or changed files for writes this
#      literal search misses)
# Compare with the previous build's inventory: a change to a protected path
# (Storage/, core/, ffi/) or to a confirmed writer file restarts the M5
# 2-week clock.
# Usage: scripts/checksum-inventory.sh <build-number> [notes]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BUILD="${1:?build number}"
NOTES="${2:-}"

echo "#### TestFlight build $BUILD ($(date -u +%Y-%m-%dT%H:%MZ))"
echo
[ -n "$NOTES" ] && { echo "$NOTES"; echo; }
echo "Confirmed writer/builder files (\`store.append(\`):"
echo
grep -rl 'store.append(' ios/WorkoutApp/WorkoutApp --include='*.swift' | sort | sed 's/^/* `/; s/$/`/'
echo
echo "<details><summary>Checksum inventory</summary>"
echo
echo '```text'
{
  find ios/WorkoutApp -name '*.swift' -not -path '*/build/*'
  find core ffi -name '*.rs' -not -path '*/target/*'
} | LC_ALL=C sort | xargs shasum -a 256
echo '```'
echo
echo "</details>"
