#!/usr/bin/env bash
# E6 checksum inventory (glance pass §9): prints a Markdown block for the
# CHANGELOG entry of a TestFlight build.
#   1. SHA-256 of every Swift source file, every Rust file in core/ and ffi/,
#      and the root Cargo.toml, Cargo.lock and rust-toolchain.toml (a
#      dependency or toolchain change moves what core/ compiles against
#      without changing a hashed .rs file; Epic 1b design, "Also during the
#      gate")
#   2. the confirmed diary writer/builder files (starting point: files that
#      call `store.append(`, `store.restore(` or `store.rebuild(`; review new
#      or changed files for writes this literal search misses)
# The root Cargo files and the restore/rebuild search were added after build 5.
# Their first appearance is a new line, not a change to a protected file.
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
echo "Confirmed writer/builder files (\`store.append(\`, \`store.restore(\`, \`store.rebuild(\`):"
echo
grep -rlE 'store\.(append|restore|rebuild)\(' ios/WorkoutApp/WorkoutApp --include='*.swift' | sort | sed 's/^/* `/; s/$/`/'
echo
echo "<details><summary>Checksum inventory</summary>"
echo
echo '```text'
{
  find ios/WorkoutApp -name '*.swift' -not -path '*/build/*'
  find core ffi -name '*.rs' -not -path '*/target/*'
  printf '%s\n' Cargo.toml Cargo.lock rust-toolchain.toml
} | LC_ALL=C sort | xargs shasum -a 256
echo '```'
echo
echo "</details>"
