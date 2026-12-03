"""Exposes locked conda-forge environments as Bazel executables.

Packages are only downloaded and unpacked; nothing from them runs while fetching.
"""

_PLATFORMS = {
    "linux-64": ("linux", "x86_64"),
    "linux-aarch64": ("linux", "arm64"),
    "osx-64": ("macos", "x86_64"),
    "osx-arm64": ("macos", "arm64"),
}

_LAUNCHER = """#!/usr/bin/env bash
# --- begin runfiles.bash initialization v3 ---
set -uo pipefail; set +e; f=bazel_tools/tools/bash/runfiles/runfiles.bash
source "${{RUNFILES_DIR:-/dev/null}}/$f" 2>/dev/null || \\
  source "$(grep -sm1 "^$f " "${{RUNFILES_MANIFEST_FILE:-/dev/null}}" | cut -f2- -d' ')" 2>/dev/null || \\
  source "$0.runfiles/$f" 2>/dev/null || \\
  {{ echo>&2 "ERROR: cannot find $f"; exit 1; }}; f=; set -e
# --- end runfiles.bash initialization v3 ---
bin="$(rlocation "{repo}/prefix/{binary}")"
prefix="${{bin%/{binary}}}"
{exports}
exec "$bin" "$@"
"""

def _package_repo_impl(rctx):
    for i, package in enumerate(rctx.attr.packages):
        url, sha256 = package.split("#")
        if url.endswith(".conda"):
            # A .conda file is a zip holding the payload as pkg-*.tar.zst.
            staging = "staging%d" % i
            rctx.download_and_extract(url, output = staging, sha256 = sha256, type = "zip")
            parts = {e.basename.split("-")[0]: e for e in rctx.path(staging).readdir()}
            rctx.extract(parts["info"], output = staging)

            # Metapackages ship an empty payload, which Bazel refuses to extract.
            if json.decode(rctx.read(staging + "/info/paths.json"))["paths"]:
                rctx.extract(parts["pkg"], output = "prefix")
            rctx.delete(staging)
        else:
            rctx.download_and_extract(url, output = "prefix", sha256 = sha256)

    build = [
        'load("@rules_shell//shell:sh_binary.bzl", "sh_binary")',
        "",
        "filegroup(",
        '    name = "prefix",',
        '    srcs = glob(["prefix/**"], exclude = ["prefix/man/**", "prefix/share/doc/**", "prefix/share/man/**"]),',
        '    visibility = ["//visibility:public"],',
        ")",
    ]
    for name, spec in json.decode(rctx.attr.tools).items():
        exports = "\n".join([
            'export {var}="${{{var}:-$prefix/{path}}}"'.format(var = var, path = path)
            for var, path in spec.get("env", {}).items()
        ])
        rctx.file(name + ".sh", _LAUNCHER.format(repo = rctx.name, binary = spec["binary"], exports = exports), executable = True)
        build += [
            "",
            "sh_binary(",
            '    name = "%s",' % name,
            '    srcs = ["%s.sh"],' % name,
            '    data = [":prefix"],',
            '    visibility = ["//visibility:public"],',
            '    deps = ["@rules_shell//shell/runfiles"],',
            ")",
        ]
    rctx.file("BUILD.bazel", "\n".join(build) + "\n")

_package_repo = repository_rule(
    implementation = _package_repo_impl,
    attrs = {
        "packages": attr.string_list(mandatory = True),
        "tools": attr.string(mandatory = True),
    },
)

def _hub_repo_impl(rctx):
    build = []
    for platform, (os, cpu) in _PLATFORMS.items():
        build += [
            "config_setting(",
            '    name = "%s",' % platform,
            '    constraint_values = ["@platforms//os:%s", "@platforms//cpu:%s"],' % (os, cpu),
            ")",
            "",
        ]
    for name, environment in rctx.attr.tools.items():
        build += ["alias(", '    name = "%s",' % name, "    actual = select({"]
        build += [
            '        ":{p}": "@conda_{e}_{p}//:{n}",'.format(p = platform, e = environment, n = name)
            for platform in _PLATFORMS
        ]
        build += ["    }),", '    visibility = ["//visibility:public"],', ")", ""]
    rctx.file("BUILD.bazel", "\n".join(build))

_hub_repo = repository_rule(
    implementation = _hub_repo_impl,
    attrs = {"tools": attr.string_dict(mandatory = True)},
)

def _conda_impl(mctx):
    lock = json.decode(mctx.read(Label("//conda:conda.lock.json")))
    tools = json.decode(mctx.read(Label("//conda:tools.json")))
    for environment, platforms in lock.items():
        mine = {n: t for n, t in tools.items() if t["environment"] == environment}
        for platform in _PLATFORMS:
            if platform not in platforms:
                fail("conda environment %s has no lock for %s" % (environment, platform))
            _package_repo(
                name = "conda_%s_%s" % (environment, platform),
                packages = ["%s#%s" % (p["url"], p["sha256"]) for p in platforms[platform]],
                tools = json.encode(mine),
            )
    _hub_repo(name = "conda_tools", tools = {n: t["environment"] for n, t in tools.items()})

conda = module_extension(implementation = _conda_impl)
