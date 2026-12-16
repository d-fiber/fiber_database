#!/usr/bin/env bash
set -euo pipefail

base="$1"
head="$2"
pattern='^(build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test)(\([a-z0-9_-]+\))?!?: [^[:space:]].*[^.]$'

if [[ -z "$base" || "$base" =~ ^0+$ ]]; then
  revisions=(-1 "$head")
else
  revisions=("$base..$head")
fi

failed=0
while IFS=$'\t' read -r author subject; do
  [[ -z "$subject" ]] && continue
  if [[ "$author" == "dependabot[bot]" ]]; then
    continue
  fi
  subject="$(sed -E 's/ \(#[0-9]+\)$//' <<< "$subject")"
  if [[ ! "$subject" =~ $pattern ]]; then
    echo "Not Conventional Commits, or ends with a period: $subject" >&2
    failed=1
  elif [[ "${#subject}" -gt 72 ]]; then
    echo "Longer than 72 characters (${#subject}): $subject" >&2
    failed=1
  fi
done < <(git log --no-merges --format='%an%x09%s' "${revisions[@]}")

if [[ "$failed" -eq 0 ]]; then
  echo "Every commit message follows Conventional Commits in 72 characters at most."
fi
exit "$failed"
