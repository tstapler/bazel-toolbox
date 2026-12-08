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
set -euo pipefail
# Look only for our own file, and export nothing: a tool started from here (socat EXEC, a tmux
# pane) may be another toolbox tool with different runfiles. This launcher's own tree comes first.
bin=""
for root in "$0.runfiles" "${RUNFILES_DIR:-}" "${0%%.runfiles/*}.runfiles"; do
  if [[ -n "$root" && -x "$root/@REPO@/prefix/@BINARY@" ]]; then
    bin="$root/@REPO@/prefix/@BINARY@"
    break
  fi
done
[[ -n "$bin" ]] || { echo "bazel-toolbox: cannot find @BINARY@ in the runfiles of $0" >&2; exit 1; }
# Absolute, because some tools change directory (tmux panes) after reading these paths.
case "$bin" in /*) ;; *) bin="$PWD/$bin" ;; esac
prefix="${bin%/@BINARY@}"
# macOS packages can keep the library paths of their build machine; find those by name here.
if [[ "$OSTYPE" == darwin* ]]; then
  export DYLD_FALLBACK_LIBRARY_PATH="$prefix/lib${DYLD_FALLBACK_LIBRARY_PATH:+:$DYLD_FALLBACK_LIBRARY_PATH}"
fi
args=()
@SETUP@
exec "$bin" ${args[@]+"${args[@]}"} "$@"
"""

_FONTCONFIG_SETUP = """export FONTCONFIG_FILE="${TOOLBOX_FONTCONFIG_FILE:-$prefix/toolbox-fonts.conf}"
export PANGOCAIRO_BACKEND=fontconfig
cache="${XDG_CACHE_HOME:-${HOME:-/nonexistent}/.cache}"
if [[ ! -w "$cache" ]]; then
  # The name is predictable and /tmp is shared, so use it only if it is really ours.
  cache="${TMPDIR:-/tmp}/bazel-toolbox-cache-$(id -u)"
  (umask 077 && mkdir "$cache") 2>/dev/null || true
  [[ -d "$cache" && -O "$cache" && ! -L "$cache" ]] || cache="$(mktemp -d)" || cache=/nonexistent
  export XDG_CACHE_HOME="$cache"
fi
"""

# resvg skips symlinked files when scanning a directory, and runfiles are symlinks.
_FONT_FILES_SETUP = """args+=(--skip-system-fonts)
# resvg rejects a repeated flag, so add a default family only where the caller gave none.
default_font() {
  local flag="$1" value="$2" arg
  shift 2
  for arg in "$@"; do
    case "$arg" in "$flag" | "$flag"=*) return 0 ;; esac
  done
  args+=("$flag" "$value")
}
default_font --font-family Ubuntu "$@"
default_font --sans-serif-family Ubuntu "$@"
default_font --serif-family Ubuntu "$@"
default_font --monospace-family "DejaVu Sans Mono" "$@"
for arg in "$@"; do [[ "$arg" == --skip-system-fonts ]] && args=("${args[@]:1}"); done
for font in "$prefix"/fonts/*.ttf; do args+=(--use-font-file "$font"); done"""

# Only the packaged fonts, so rendering does not depend on what the host has installed.
_FONTS_CONF = """<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <dir prefix="relative">fonts</dir>
  <cachedir prefix="xdg">fontconfig</cachedir>
  <alias><family>sans-serif</family><prefer><family>Ubuntu</family></prefer></alias>
  <alias><family>serif</family><prefer><family>Ubuntu</family></prefer></alias>
  <alias><family>monospace</family><prefer><family>DejaVu Sans Mono</family></prefer></alias>
</fontconfig>
"""

def _export(var, value):
    # Relative entries are inside the environment. TOOLBOX_<VAR> overrides; a host <VAR> does not.
    parts = [p if p.startswith("/") else "$prefix/" + p for p in value.split(":")]
    return 'export %s="${TOOLBOX_%s:-%s}"' % (var, var, ":".join(parts))

def _launcher(repo, spec):
    setup = [_export(var, value) for var, value in spec.get("env", {}).items()]
    if spec.get("fontconfig"):
        setup.append(_FONTCONFIG_SETUP)
    if spec.get("font_files"):
        setup.append(_FONT_FILES_SETUP)
    return (_LAUNCHER.replace("@REPO@", repo)
        .replace("@BINARY@", spec["binary"])
        .replace("@SETUP@", "\n".join(setup)))

def _package_repo_impl(rctx):
    for i, package in enumerate(rctx.attr.packages):
        url, sha256 = package.split("#")
        if url.endswith(".conda"):
            # A .conda file is a zip holding the payload as pkg-*.tar.zst.
            staging = "staging%d" % i
            rctx.download_and_extract(url, output = staging, sha256 = sha256, type = "zip")
            parts = {e.basename.split("-")[0]: e for e in rctx.path(staging).readdir()}

            # info/ is kept: it holds the package's licence texts.
            rctx.extract(parts["info"], output = "packages/%d" % i)

            # Metapackages ship an empty payload, which Bazel refuses to extract.
            if json.decode(rctx.read("packages/%d/info/paths.json" % i))["paths"]:
                rctx.extract(parts["pkg"], output = "prefix")
            rctx.delete(staging)

            # Some payloads ship an info/ of their own, licences included.
            if rctx.path("prefix/info").exists:
                rctx.rename("prefix/info", "packages/%d/payload-info" % i)
        else:
            rctx.download_and_extract(url, output = "prefix", sha256 = sha256)

            # These carry info/ beside the payload; move it so packages do not overwrite each other's.
            if rctx.path("prefix/info").exists:
                rctx.rename("prefix/info", "packages/%d/info" % i)

    # Our own builds of single libraries, over the packaged files of the same name.
    if rctx.attr.overlay:
        url, sha256 = rctx.attr.overlay.split("#")
        rctx.download_and_extract(url, output = "overlay", sha256 = sha256)
        for lib in rctx.path("overlay/lib").readdir():
            target = rctx.path("prefix/lib/" + lib.basename)
            if not target.exists:
                fail("%s has %s, which no package here provides" % (url, lib.basename))
            rctx.delete(target)
            rctx.rename(lib, target)
        rctx.rename("overlay/licenses", "packages/overlay/info/licenses")
        rctx.delete("overlay")

    rctx.file("prefix/toolbox-fonts.conf", _FONTS_CONF)
    build = [
        'load("@rules_shell//shell:sh_binary.bzl", "sh_binary")',
        "",
        "filegroup(",
        '    name = "prefix",',
        '    srcs = glob(["prefix/**"], exclude = ["prefix/man/**", "prefix/share/doc/**", "prefix/share/man/**"]),',
        '    visibility = ["//visibility:public"],',
        ")",
        "",
        "filegroup(",
        '    name = "licenses",',
        '    srcs = glob(["packages/*/info/licenses/**", "packages/*/payload-info/licenses/**"], allow_empty = True),',
        '    visibility = ["//visibility:public"],',
        ")",
    ]
    for name, spec in json.decode(rctx.attr.tools).items():
        rctx.file(name + ".sh", _launcher(rctx.name, spec), executable = True)
        build += [
            "",
            "sh_binary(",
            '    name = "%s",' % name,
            '    srcs = ["%s.sh"],' % name,
            '    data = [":prefix"],',
            '    visibility = ["//visibility:public"],',
            ")",
        ]
    rctx.file("BUILD.bazel", "\n".join(build) + "\n")

_package_repo = repository_rule(
    implementation = _package_repo_impl,
    attrs = {
        "overlay": attr.string(),
        "packages": attr.string_list(mandatory = True),
        "tools": attr.string(mandatory = True),
    },
)

def _checked(package, platform):
    url, sha256 = package["url"], package["sha256"]
    if len(sha256) != 64 or sha256.strip("0123456789abcdef"):
        fail("conda.lock.json: %s has no valid sha256" % url)
    if not [d for d in (platform, "noarch") if url.startswith("https://conda.anaconda.org/conda-forge/%s/" % d)]:
        fail("conda.lock.json: %s is not a conda-forge %s package" % (url, platform))
    return "%s#%s" % (url, sha256)

def _checked_overlay(pin, packages):
    url, sha256 = pin["url"], pin["sha256"]
    if len(sha256) != 64 or sha256.strip("0123456789abcdef"):
        fail("overlay.lock.json: %s has no valid sha256" % url)
    if not url.startswith("https://github.com/tstapler/bazel-toolbox/releases/download/"):
        fail("overlay.lock.json: %s is not a bazel-toolbox release asset" % url)

    # The build matches one package; a newer one needs a new build (libvpx/build.sh).
    if "/releases/download/%s-" % pin["replaces"].rsplit("-", 1)[0] not in url:
        fail("overlay.lock.json: %s is not a build of the version in %s" % (url, pin["replaces"]))
    if not [p for p in packages if p["url"].endswith("/" + pin["replaces"])]:
        fail("overlay.lock.json: %s is built to replace %s, which is no longer locked" % (url, pin["replaces"]))
    return "%s#%s" % (url, sha256)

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
    for environment in {e: None for e in rctx.attr.tools.values()}:
        build += ["alias(", '    name = "%s_licenses",' % environment, "    actual = select({"]
        build += [
            '        ":{p}": "@conda_{e}_{p}//:licenses",'.format(p = platform, e = environment)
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
    overlays = json.decode(mctx.read(Label("//conda:overlay.lock.json")))
    for environment, platforms in lock.items():
        mine = {n: t for n, t in tools.items() if t["environment"] == environment}
        for platform in _PLATFORMS:
            if platform not in platforms:
                fail("conda environment %s has no lock for %s" % (environment, platform))
            pin = overlays.get(environment, {}).get(platform)
            _package_repo(
                overlay = _checked_overlay(pin, platforms[platform]) if pin else "",
                name = "conda_%s_%s" % (environment, platform),
                packages = [_checked(p, platform) for p in platforms[platform]],
                tools = json.encode(mine),
            )
    _hub_repo(name = "conda_tools", tools = {n: t["environment"] for n, t in tools.items()})

conda = module_extension(implementation = _conda_impl)
