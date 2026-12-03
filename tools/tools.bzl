"""Every tool the toolbox exposes, by where it comes from."""

# Publisher binaries pinned in //:multitool.lock.json.
TOOLS = [
    "actionlint",
    "buildifier",
    "buildozer",
    "cwebp",
    "gh",
    "hugo",
    "jq",
    "multitool",
    "pixi",
    "shellcheck",
    "shfmt",
    "yq",
    "zizmor",
]

# conda-forge environments described in //conda.
CONDA_TOOLS = [
    "ffmpeg",
    "ffprobe",
    "resvg",
    "rsvg-convert",
    "socat",
    "tesseract",
    "tmux",
]

# Their environments (conda/pixi.toml); each has a //tools:<environment>_licenses target.
CONDA_ENVIRONMENTS = [
    "ffmpeg",
    "librsvg",
    "resvg",
    "socat",
    "tesseract",
    "tmux",
]
