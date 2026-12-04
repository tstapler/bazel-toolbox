#!/usr/bin/env bash
# Usage: install.sh <bin dir> <tool>...
# Builds the tools in this checkout and writes a wrapper for each into <bin dir>, which is added to
# GITHUB_PATH. The wrappers point into this checkout's Bazel outputs, so keep it in place.
set -euo pipefail

[[ $# -ge 2 ]] || { echo "usage: install.sh <bin dir> <tool>..." >&2; exit 2; }
bin=$1
shift
targets=()
for tool in "$@"; do
  [[ $tool =~ ^[a-z][a-z0-9-]*$ && $tool != all && $tool != all-targets ]] || { echo "bazel-toolbox: bad tool name '$tool'" >&2; exit 2; }
  targets+=("//tools:$tool")
done
mkdir -p "$bin"
bin=$(cd "$bin" && pwd)
cd "$(dirname "$0")/.."

# The caller's repository may have selected another Bazel version for itself.
unset USE_BAZEL_VERSION
bazel=$(command -v bazelisk || command -v bazel) || { echo "bazel-toolbox: bazel or bazelisk is required" >&2; exit 1; }
# The caller's own rc files (a remote cache, another output base) must not change this build.
startup=(--nohome_rc --nosystem_rc)
# Only hash-checked downloads go in the saved cache; the extracted-repository cache is not checked.
flags=(--repository_cache="$HOME/.cache/bazel-toolbox-repo" --repo_contents_cache=)
trap '"$bazel" "${startup[@]}" shutdown >/dev/null 2>&1 || true' EXIT

"$bazel" "${startup[@]}" build "${flags[@]}" "${targets[@]}"
execroot=$("$bazel" "${startup[@]}" info "${flags[@]}" execution_root)
for tool in "$@"; do
  path=$("$bazel" "${startup[@]}" cquery "${flags[@]}" "//tools:$tool" --output=starlark --starlark:expr=target.files_to_run.executable.path)
  [[ -x $execroot/$path ]] || { echo "bazel-toolbox: //tools:$tool built no executable at $execroot/$path" >&2; exit 1; }
  printf '#!/usr/bin/env bash\nexec %q "$@"\n' "$execroot/$path" >"$bin/$tool"
  chmod +x "$bin/$tool"
done
echo "$bin" >>"${GITHUB_PATH:-/dev/null}"
echo "bazel-toolbox: installed $* in $bin"
