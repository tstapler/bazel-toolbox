#!/usr/bin/env bash
# Our libvpx records its configure line; conda-forge's has no --target. Run with //tools:ffmpeg as data.
set -euo pipefail
lib="$(find -L "$TEST_SRCDIR" -name 'libvpx.so.[0-9]*.[0-9]*.[0-9]*' -path '*/prefix/lib/*' | head -1)"
[[ -n "$lib" ]] || { echo "no libvpx in the runfiles"; exit 1; }
grep -aq -- '--target=x86_64-linux-gcc' "$lib" || { echo "$lib is not the SIMD build"; exit 1; }
