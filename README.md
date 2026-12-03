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

| Tools | linux x86_64 | linux arm64 | macOS |
|---|---|---|---|
| actionlint, buildifier, buildozer, cwebp, gh, jq, multitool, shellcheck, shfmt, yq, zizmor | yes | yes | yes |
| resvg | yes | no | yes |
| hugo (extended) | yes | yes | no |
| ffmpeg, ffprobe (GPL build) | yes | yes | no |

Versions and checksums: [`multitool.lock.json`](multitool.lock.json).
`bazel test //...` checks every tool runs; `e2e/consumer` checks use from another module.

## Licence

MIT covers this repository's files. The downloaded or built tools keep their own licences.
