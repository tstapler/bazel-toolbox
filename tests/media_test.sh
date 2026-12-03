#!/usr/bin/env bash
# SVG -> PNG -> WebP, then probe and transcode: the chain media pipelines need.
set -euo pipefail
resvg="$1" cwebp="$2" ffmpeg="$3" ffprobe="$4"
cd "$TEST_TMPDIR"
echo '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="48"><rect width="64" height="48" fill="red"/></svg>' >in.svg
"$TEST_SRCDIR/$TEST_WORKSPACE/$resvg" in.svg out.png
"$TEST_SRCDIR/$TEST_WORKSPACE/$cwebp" -quiet out.png -o out.webp
"$TEST_SRCDIR/$TEST_WORKSPACE/$ffmpeg" -v error -loop 1 -i out.png -t 1 -c:v libx264 -pix_fmt yuv420p out.mp4
got="$("$TEST_SRCDIR/$TEST_WORKSPACE/$ffprobe" -v error -show_entries stream=codec_name,width,height -of csv=p=0 out.mp4)"
[[ "$got" == "h264,64,48" ]] || { echo "unexpected: $got"; exit 1; }
test -s out.webp
