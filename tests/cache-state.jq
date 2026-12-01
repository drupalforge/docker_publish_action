include "cache-state";

[
  ({platforms: ["linux/amd64", "linux/arm64"], hashes: {"linux/amd64": "abc", "linux/arm64": "abc"}}
    | cache_state_current(.; ["linux/amd64", "linux/arm64"]; "abc")),
  ({platforms: ["linux/amd64", "linux/arm64"], hashes: {"linux/amd64": "abc", "linux/arm64": "old"}}
    | cache_state_current(.; ["linux/amd64", "linux/arm64"]; "abc") | not),
  ({platforms: ["linux/amd64"], hashes: {"linux/amd64": "abc"}}
    | cache_state_current(.; ["linux/amd64", "linux/arm64"]; "abc") | not),
  ({platforms: ["linux/amd64", "linux/arm64"], hashes: {"linux/amd64": "abc", "linux/arm64": "abc"}}
    | cache_state_current(.; ["linux/arm64", "linux/amd64"]; "abc") | not),
  ({} | cache_state_current(.; ["linux/amd64"]; "abc") | not)
] | all
