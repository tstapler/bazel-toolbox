#!/usr/bin/env bash
# Brings pixi.lock and conda.lock.json in line with conda/pixi.toml. It keeps locked versions that
# still satisfy the manifest; delete conda/pixi.lock first to take newer builds.
set -euo pipefail
cd "$(dirname "$0")/.."
bazel build //tools:pixi //tools:yq //tools:jq
execroot="$(bazel info execution_root)"
tool() {
  local path
  path="$(bazel cquery --output=files "//tools:$1" | head -1)"
  echo "$execroot/$path"
}
pixi="$(tool pixi)"
yq="$(tool yq)"
jq="$(tool jq)"
"$pixi" lock --manifest-path conda/pixi.toml
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
"$yq" -o=json conda/pixi.lock | "$jq" -S -f conda/lock.jq >"$tmp"
cp "$tmp" conda/conda.lock.json
