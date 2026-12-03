#!/usr/bin/env bash
set -euo pipefail
here="$PWD"
tesseract="$here/$1" socat="$here/$2" image="$here/$3"
cd "$TEST_TMPDIR"
text="$("$tesseract" "$image" stdout 2>err.log)" || { cat err.log; exit 1; }
grep -F "HELLO TOOLBOX" <<<"$text" || { echo "OCR read: $text"; cat err.log; exit 1; }
got="$(echo ping | "$socat" - EXEC:cat)"
[[ "$got" == "ping" ]] || { echo "socat echoed: $got"; exit 1; }
