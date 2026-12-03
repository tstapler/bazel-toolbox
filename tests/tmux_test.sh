#!/usr/bin/env bash
# A pane started in another directory must still find the packaged terminfo.
# Always uses a private socket, so it can never reach the user's tmux server.
set -euo pipefail
tmux="$PWD/$1"
dir="$(mktemp -d /tmp/tbx.XXXXXX)" # unix socket paths are short; TEST_TMPDIR is not
trap '"$tmux" -S "$dir/s" kill-server 2>/dev/null || true; rm -rf "$dir"' EXIT
"$tmux" -S "$dir/s" -f /dev/null new-session -d -c "$dir" \
  'test -d "${TERMINFO_DIRS%%:*}" && echo ok >result || echo "missing $TERMINFO_DIRS" >result'
for _ in $(seq 100); do [[ -s "$dir/result" ]] && break; sleep 0.1; done
[[ "$(cat "$dir/result")" == ok ]] || { cat "$dir/result"; exit 1; }
