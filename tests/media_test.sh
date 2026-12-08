#!/usr/bin/env bash
# SVG text -> PNG (both renderers) -> OCR, then WebP, H.264, VP8 and VP9. Only packaged fonts may be used.
set -euo pipefail
here="$PWD"
resvg="$here/$1" rsvg="$here/$2" cwebp="$here/$3" ffmpeg="$here/$4" ffprobe="$here/$5" tesseract="$here/$6"
cd "$TEST_TMPDIR"
cat >in.svg <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" width="640" height="120"><rect width="640" height="120" fill="white"/>
<text x="30" y="82" font-family="sans-serif" font-size="56" fill="black">HELLO TOOLBOX</text></svg>
SVG
"$resvg" in.svg a.png
# The caller's own font flags must still work next to the launcher's defaults.
"$resvg" --skip-system-fonts --font-family "DejaVu Sans Mono" --sans-serif-family=Ubuntu \
  --serif-family Ubuntu --monospace-family Ubuntu in.svg flags.png
"$rsvg" in.svg -o b.png
"$ffmpeg" -v error -f lavfi -i color=white:s=640x120 -frames:v 1 \
  -vf "drawtext=text='HELLO TOOLBOX':font=sans-serif:fontsize=56:x=30:y=30" c.png
for image in a.png b.png c.png flags.png; do
  text="$("$tesseract" "$image" stdout 2>err.log)" || { cat err.log; exit 1; }
  grep -F "HELLO TOOLBOX" <<<"$text" || { echo "$image: OCR read '$text'"; exit 1; }
done
"$cwebp" -quiet a.png -o out.webp
"$ffmpeg" -v error -loop 1 -i b.png -t 1 -c:v libx264 -pix_fmt yuv420p out.mp4
got="$("$ffprobe" -v error -show_entries stream=codec_name,width,height -of csv=p=0 out.mp4)"
[[ "$got" == "h264,640,120" ]] || { echo "unexpected: $got"; exit 1; }
test -s out.webp
for codec in libvpx:vp8:yuv420p libvpx-vp9:vp9:yuv420p libvpx-vp9:vp9:yuv420p10le; do
  IFS=: read -r encoder name format <<<"$codec"
  "$ffmpeg" -v error -y -loop 1 -i b.png -t 1 -c:v "$encoder" -pix_fmt "$format" -b:v 1M out.webm
  "$ffmpeg" -v error -xerror -i out.webm -f null -
  got="$("$ffprobe" -v error -show_entries stream=codec_name,pix_fmt -of csv=p=0 out.webm)"
  [[ "$got" == "$name,$format" ]] || { echo "unexpected: $got"; exit 1; }
done
