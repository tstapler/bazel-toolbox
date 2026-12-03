#!/usr/bin/env bash
# Usage: version_test.sh <tool> <expected substring> <version flag>
set -euo pipefail
out="$("$1" "$3" 2>&1)" || { echo "$out"; exit 1; }
grep -F -- "$2" <<<"$out" || { echo "want '$2' in:"; echo "$out"; exit 1; }
