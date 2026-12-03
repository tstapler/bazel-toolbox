#!/usr/bin/env bash
# Usage: install.sh <bin dir> <tool>...
# Builds the tools in this checkout and writes a wrapper for each into <bin dir>, which is added to
# GITHUB_PATH. The wrappers point into this checkout's Bazel outputs, so keep it in place.
set -euo pipefail
set -f # tool names arrive word-split; never expand them as globs

[[ $# -ge 2 ]] || { echo "usage: install.sh <bin dir> <tool>..." >&2; exit 2; }
bin=$1
shift
targets=()
for tool in "$@"; do
  [[ $tool =~ ^[a-z][a-z0-9-]*$ ]] || { echo "bazel-toolbox: bad tool name '$tool'" >&2; exit 2; }
  targets+=("//tools:$tool")
done
mkdir -p "$bin"
bin=$(cd "$bin" && pwd)
cd "$(dirname "$0")/.."

# The caller's repository may have selected another Bazel version for itself.
unset USE_BAZEL_VERSION
bazel=$(command -v bazelisk || command -v bazel) || { echo "bazel-toolbox: bazel or bazelisk is required" >&2; exit 1; }
flags=(--repository_cache="${BAZEL_TOOLBOX_REPOSITORY_CACHE:-$HOME/.cache/bazel-toolbox-repo}")
trap '"$bazel" shutdown >/dev/null 2>&1 || true' EXIT

"$bazel" build "${flags[@]}" "${targets[@]}"
execroot=$("$bazel" info "${flags[@]}" execution_root)
for tool in "$@"; do
  path=$("$bazel" cquery "${flags[@]}" "//tools:$tool" --output=starlark --starlark:expr=target.files_to_run.executable.path)
  [[ -x $execroot/$path ]] || { echo "bazel-toolbox: //tools:$tool built no executable at $execroot/$path" >&2; exit 1; }
  printf '#!/usr/bin/env bash\nexec %q "$@"\n' "$execroot/$path" >"$bin/$tool"
  chmod +x "$bin/$tool"
done
echo "$bin" >>"${GITHUB_PATH:-/dev/null}"
echo "bazel-toolbox: installed $* in $bin"
