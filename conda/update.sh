#!/usr/bin/env bash
# Re-solves conda/pixi.toml and rewrites conda.lock.json. Run from anywhere in the repository.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
bazel build //tools:pixi //tools:yq //tools:jq
tool() { echo "$root/$(bazel cquery --output=files "//tools:$1" 2>/dev/null | head -1)"; }
pixi="$(tool pixi)" yq="$(tool yq)" jq="$(tool jq)"
"$pixi" lock --manifest-path conda/pixi.toml
"$yq" -o=json conda/pixi.lock | "$jq" -S '
  (.packages | map(select(.conda) | {key: .conda, value: .sha256}) | from_entries) as $sha
  | .environments | del(.default)
  | map_values(.packages | map_values(
      map(select(.conda) | {url: .conda, sha256: ($sha[.conda] // error("no sha256 for " + .conda))})))
' >conda/conda.lock.json
