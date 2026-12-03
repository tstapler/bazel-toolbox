# bazel-toolbox

Pinned command-line tools shared by tstapler's Bazel repositories, built on
[`rules_multitool`](https://github.com/bazel-contrib/rules_multitool).

```starlark
bazel_dep(name = "bazel_toolbox", version = "0.1.0")
git_override(
    module_name = "bazel_toolbox",
    remote = "https://github.com/tstapler/bazel-toolbox.git",
    commit = "<full sha>",
)
```

```sh
bazel run @bazel_toolbox//tools:jq -- --version
```

Every tool works on Linux and macOS, x86_64 and arm64. `tests/platform_coverage_test.sh` fails
if a lock is missing one.

| Source | Tools | Pins |
|---|---|---|
| Publisher's static binary | actionlint, buildifier, buildozer, cwebp, gh, hugo (universal `.pkg` on macOS), jq, multitool, pixi, shellcheck, shfmt, yq, zizmor | [`multitool.lock.json`](multitool.lock.json) |
| [conda-forge](https://conda-forge.org) packages | ffmpeg and ffprobe (GPL build), resvg, rsvg-convert, socat, tesseract, tmux | [`conda/conda.lock.json`](conda/conda.lock.json) |

Nothing is compiled. Systems older than glibc 2.28 or macOS 13 are not covered by the conda-forge set.

To change a conda-forge tool, edit [`conda/pixi.toml`](conda/pixi.toml) and
[`conda/tools.json`](conda/tools.json), then run `conda/update.sh`.

`bazel test //...` exercises the tools; `e2e/consumer` checks use from another module.

## Licence

MIT covers this repository's files. The downloaded or built tools keep their own licences.
