#!/usr/bin/env bash
set -euo pipefail

base_ref="$1"

version_of() {
  sed -n 's/^version:[[:space:]]*\([^[:space:]]*\).*/\1/p' "$1" | head -n 1
}

current="$(version_of pubspec.yaml)"

if [[ -z "$base_ref" || "$base_ref" =~ ^0+$ ]]; then
  echo "No previous commit to compare with: the first version of main is published by hand."
  echo "changed=false" >> "${GITHUB_OUTPUT:-/dev/null}"
  exit 0
fi
previous=""
if git cat-file -e "$base_ref:pubspec.yaml" 2>/dev/null; then
  previous="$(git show "$base_ref:pubspec.yaml" | sed -n 's/^version:[[:space:]]*\([^[:space:]]*\).*/\1/p' | head -n 1)"
fi

if [[ -z "$current" ]]; then
  echo "pubspec.yaml has no version." >&2
  exit 1
fi

if [[ "$current" == "$previous" ]]; then
  echo "Version unchanged ($current): nothing to release."
  echo "changed=false" >> "${GITHUB_OUTPUT:-/dev/null}"
  exit 0
fi

if [[ -n "$previous" ]]; then
  highest="$(printf '%s\n%s\n' "$previous" "$current" | sort -V | tail -n 1)"
  if [[ "$highest" != "$current" ]]; then
    echo "The version goes back from $previous to $current." >&2
    exit 1
  fi
fi

first_heading="$(grep -m 1 '^## ' CHANGELOG.md || true)"
if [[ "$first_heading" != "## $current" ]]; then
  echo "CHANGELOG.md must start with '## $current', found '${first_heading:-nothing}'." >&2
  exit 1
fi

entries="$(awk -v heading="## $current" '
  $0 == heading { inside = 1; next }
  inside && /^## / { exit }
  inside && /^[*-] [^[:space:]]/ { count++ }
  END { print count + 0 }
' CHANGELOG.md)"
if [[ "$entries" -eq 0 ]]; then
  echo "The '## $current' section of CHANGELOG.md lists no change." >&2
  exit 1
fi

echo "Release $current: ${previous:-first version} -> $current, $entries change(s) in CHANGELOG.md."
echo "changed=true" >> "${GITHUB_OUTPUT:-/dev/null}"
echo "version=$current" >> "${GITHUB_OUTPUT:-/dev/null}"
