#!/usr/bin/env bash
# Every exposed tool must be pinned, by sha256, for linux and macOS on both x86_64 and arm64.
# Usage: platform_coverage_test.sh jq multitool.lock.json conda.lock.json tools.json "<tools>" "<conda tools>" "<conda environments>" static.lock.json
set -euo pipefail
jq="$1"
problems="$("$jq" -r --arg names "$5" '
  ["linux/arm64","linux/x86_64","macos/arm64","macos/x86_64"] as $all | . as $lock
  | ($names | split(" "))[] as $tool | ($lock[$tool].binaries // []) as $b
  | (($all - [$b[] | "\(.os)/\(.cpu)"])[] | "\($tool): no pin for \(.)"),
    ($b[] | select((.sha256 | test("^[0-9a-f]{64}$") | not) or (.url | startswith("https://") | not))
      | "\($tool): unpinned or insecure \(.url)")' "$2")"
problems+="$("$jq" -r --arg names "$6" --slurpfile tools "$4" '
  ["linux-64","linux-aarch64","osx-64","osx-arm64"] as $all | . as $lock
  | ($names | split(" "))[] as $tool
  | ($tools[0][$tool].environment // null) as $env
  | if $env == null then "\($tool): not described in conda/tools.json" else
      $all[] as $p | ($lock[$env][$p] // []) as $pkgs
      | (select($pkgs | length == 0) | "\($tool): no lock for \($p)"),
        ($pkgs[] | select((.sha256 | test("^[0-9a-f]{64}$") | not)
            or (.url | test("^https://conda\\.anaconda\\.org/conda-forge/(\($p)|noarch)/") | not))
          | "\($tool): bad pin \(.url)")
    end' "$3")"
problems+="$("$jq" -r --arg listed "$7" '
  (keys - ($listed | split(" ")))[] | "conda environment \(.): missing from CONDA_ENVIRONMENTS"' "$3")"
problems+="$("$jq" -r '
  ["linux-64","linux-aarch64","osx-64","osx-arm64"] as $all
  | to_entries[] | .key as $env | .value as $pins
  | $all[] as $p | $pins[$p] as $pin
  | select($pin == null or (($pin.sha256 // "") | test("^[0-9a-f]{64}$") | not)
      or (($pin.url // "") | test("^https://github\\.com/[^/]+/[^/]+/releases/download/") | not))
  | "\($env): missing or bad static pin for \($p)"' "$8")"
[[ -z "$problems" ]] || { echo "$problems"; exit 1; }
