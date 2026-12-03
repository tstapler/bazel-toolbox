#!/usr/bin/env bash
# Every tool must be pinned for linux and macOS on both x86_64 and arm64.
set -euo pipefail
jq="$1"
missing="$("$jq" -r '
  ["linux/arm64","linux/x86_64","macos/arm64","macos/x86_64"] as $all
  | to_entries[] | select(.key != "$schema")
  | .key as $tool | ($all - [.value.binaries[] | "\(.os)/\(.cpu)"]) as $gap
  | select($gap | length > 0) | "\($tool): \($gap | join(", "))"' "$2")"
missing+="$("$jq" -r '
  ["linux-64","linux-aarch64","osx-64","osx-arm64"] as $all
  | to_entries[] | .key as $env | .value as $p
  | $all[] | select(($p[.] // []) | length == 0) | "conda \($env): \(.)"' "$3")"
[[ -z "$missing" ]] || { echo "tools missing a platform:"; echo "$missing"; exit 1; }
