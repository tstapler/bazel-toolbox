#!/usr/bin/env bash
# conda.lock.json must be exactly what conda/lock.jq makes of pixi.lock.
# Usage: lock_in_sync_test.sh yq jq pixi.lock lock.jq conda.lock.json
set -euo pipefail
diff <("$1" -o=json "$3" | "$2" -S -f "$4") <("$2" -S . "$5") ||
  { echo "conda.lock.json is out of date: run conda/update.sh"; exit 1; }
