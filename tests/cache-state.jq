include "cache-state";

[
  ({platforms: {
    "linux/amd64": {hash: "hash", image: "repo@sha256:1"},
    "linux/arm64": {hash: "hash", image: "repo@sha256:2"}
  }} | requested_platforms_current(.; ["linux/amd64", "linux/arm64"]; "hash")),
  ({platforms: {
    "linux/amd64": {hash: "hash", image: "repo@sha256:1"},
    "linux/arm64": {hash: "hash", image: "repo@sha256:2"}
  }} | can_skip_publish(.; ["linux/amd64", "linux/arm64"]; "hash"; "workflow_dispatch")),
  ({platforms: {
    "linux/amd64": {hash: "hash", image: "repo@sha256:1"},
    "linux/arm64": {hash: "hash", image: "repo@sha256:2"}
  }} | can_skip_publish(.; ["linux/amd64", "linux/arm64"]; "hash"; "push") | not),
  ({platforms: {"linux/amd64": {hash: "hash", image: "repo@sha256:1"}}}
    | requested_platforms_current(.; ["linux/amd64", "linux/arm64"]; "hash") | not),
  ({platforms: {
    "linux/amd64": {hash: "hash", image: "repo@sha256:1"},
    "linux/arm64": {hash: "stale", image: "repo@sha256:2"}
  }} | requested_platforms_current(.; ["linux/amd64", "linux/arm64"]; "hash") | not),
  ({platforms: {
    "linux/amd64": {hash: "hash", image: "repo@sha256:1"},
    "linux/arm64": {hash: "hash"}
  }} | requested_platforms_current(.; ["linux/amd64", "linux/arm64"]; "hash") | not),
  ({platforms: {
    "linux/amd64": {hash: "old-hash", image: "repo@sha256:1"},
    "linux/arm64": {hash: "old-hash", image: "repo@sha256:2"}
  }} | can_skip_publish(.; ["linux/amd64", "linux/arm64"]; "current-hash"; "workflow_dispatch") | not),
  ({} | requested_platforms_current(.; []; "hash") | not)
] | all
