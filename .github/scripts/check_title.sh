#!/usr/bin/env bash
set -euo pipefail

title="$1"
pattern='^(build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test)(\([a-z0-9_-]+\))?!?: [^[:space:]].*[^.]$'

if [[ ! "$title" =~ $pattern ]]; then
  echo "The title '$title' does not follow Conventional Commits, such as 'fix: keep a NaN found in a set'." >&2
  exit 1
fi
echo "Title follows Conventional Commits."
