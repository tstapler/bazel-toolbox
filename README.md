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

In a GitHub workflow that runs plain shell scripts, put tools on `PATH` instead (no change to the
repository's Bazel setup; it ignores your bazelrc files, proxy and mirror settings included):

```yaml
- uses: tstapler/bazel-toolbox/setup-tools@<full sha>
  with:
    tools: ffmpeg ffprobe jq
```

Every tool is pinned for Linux and macOS, x86_64 and arm64; a test fails if a pin is missing, and
CI runs the tools on all four.

| Source | Tools | Pins |
|---|---|---|
| Publisher's static binary | actionlint, buildifier, buildozer, cwebp, gh, hugo (universal `.pkg` on macOS), jq, multitool, pixi, shellcheck, shfmt, yq, zizmor | [`multitool.lock.json`](multitool.lock.json) |
| [conda-forge](https://conda-forge.org) packages | ffmpeg and ffprobe (GPL build), resvg, rsvg-convert, socat, tesseract, tmux | [`conda/conda.lock.json`](conda/conda.lock.json) |

Nothing is compiled. Systems older than glibc 2.28 or macOS 13 are not covered by the conda-forge set.

conda-forge's linux x86_64 `libvpx` has no SIMD, which made VP9 encoding about four times slower, so
that one library is ours: [`libvpx/build.sh`](libvpx/build.sh), published as a release and pinned in
[`conda/overlay.lock.json`](conda/overlay.lock.json). When the conda lock moves to another `libvpx`,
the build fails until you update the script, push a tag `libvpx-<version>-<revision>` and repin.

The conda-forge tools use their packaged fonts, CA certificates and data files, not the host's.
Set `TOOLBOX_<VAR>` (for example `TOOLBOX_SSL_CERT_FILE`) to point one elsewhere. `tesseract`
cannot read https URLs.

To add a conda-forge tool, edit [`conda/pixi.toml`](conda/pixi.toml),
[`conda/tools.json`](conda/tools.json) and `CONDA_TOOLS` in [`tools/tools.bzl`](tools/tools.bzl), add
a test, and run `conda/update.sh`.

`bazel test //...` exercises the tools; `e2e/consumer` checks use from another module.

## Licence

MIT covers this repository's files. The downloaded tools keep their own licences, several of them
GPL (including ffmpeg, socat and the readline it links); the conda-forge licence texts are at
`//tools:<environment>_licenses` (for example `librsvg_licenses` for `rsvg-convert`).
