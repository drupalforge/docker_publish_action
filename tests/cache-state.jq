include "cache-state";

[
  ({platforms: {"linux/amd64": {commit: "abc", hash: "hash", image: "repo@sha256:1"}}}
    | platform_cache_hit(.; "linux/amd64"; "abc")),
  ({platforms: {"linux/amd64": {commit: "abc", hash: "hash", image: "repo@sha256:1"}}}
    | platform_cache_hit(.; "linux/arm64"; "abc") | not),
  ({platforms: {"linux/amd64": {commit: "old", hash: "hash", image: "repo@sha256:1"}}}
    | platform_cache_hit(.; "linux/amd64"; "abc") | not),
  ({platforms: {"linux/amd64": {commit: "abc", hash: "hash"}}}
    | platform_cache_hit(.; "linux/amd64"; "abc") | not),
  ({platforms: {"linux/amd64": {commit: "abc", hash: "hash", image: "repo@sha256:1"}}}
    | platform_hash_current(.; "linux/amd64"; "hash")),
  ({platforms: {"linux/amd64": {commit: "abc", hash: "old", image: "repo@sha256:1"}}}
    | platform_hash_current(.; "linux/amd64"; "hash") | not),
  ({platforms: {"linux/amd64": {commit: "abc", hash: "hash", image: "repo@sha256:1"}}}
    | . as $state | platform_cache_hit($state; "linux/amd64"; "abc")
      and platform_cache_hit($state; "linux/amd64"; "abc"))
] | all
