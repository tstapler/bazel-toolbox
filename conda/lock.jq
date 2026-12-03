# pixi.lock (as JSON) -> conda.lock.json: environment -> platform -> [{url, sha256}].
(.packages | map(select(.conda) | {key: .conda, value: .sha256}) | from_entries) as $sha
| .environments | del(.default)
| map_values(.packages | map_values(map(
    (.conda // error("only conda packages are supported: \(.)")) as $url
    | {url: $url, sha256: ($sha[$url] // "" | if . == "" then error("no sha256 for " + $url) else . end)})))
