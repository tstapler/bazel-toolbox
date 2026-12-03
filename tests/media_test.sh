#!/usr/bin/env bash
# SVG -> PNG (both renderers) -> WebP -> H.264, then probe the result.
set -euo pipefail
here="$PWD"
resvg="$here/$1" rsvg="$here/$2" cwebp="$here/$3" ffmpeg="$here/$4" ffprobe="$here/$5"
cd "$TEST_TMPDIR"
echo '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="48"><rect width="64" height="48" fill="red"/></svg>' >in.svg
"$resvg" in.svg a.png
"$rsvg" in.svg -o b.png
"$cwebp" -quiet a.png -o out.webp
"$ffmpeg" -v error -loop 1 -i b.png -t 1 -c:v libx264 -pix_fmt yuv420p out.mp4
got="$("$ffprobe" -v error -show_entries stream=codec_name,width,height -of csv=p=0 out.mp4)"
[[ "$got" == "h264,64,48" ]] || { echo "unexpected: $got"; exit 1; }
test -s out.webp
