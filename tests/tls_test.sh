#!/usr/bin/env bash
# Certificate verification must work with the packaged CA bundle. Needs network access.
set -euo pipefail
socat="$PWD/$1" ffmpeg="$PWD/$2"
# stdin stays open briefly: socat shuts the TLS session down as soon as its input ends.
got="$({ printf 'HEAD / HTTP/1.0\r\nHost: github.com\r\n\r\n'; sleep 5; } |
  "$socat" -t10 - OPENSSL:github.com:443,verify=1)" || { echo "socat failed: $got"; exit 1; }
[[ "$got" == HTTP/* ]] || { echo "socat read: $got"; exit 1; }
out="$("$ffmpeg" -hide_banner -tls_verify 1 -rw_timeout 20000000 -i https://github.com/ 2>&1 || true)"
grep -q "Invalid data" <<<"$out" || { echo "ffmpeg did not get past TLS:"; echo "$out"; exit 1; }
