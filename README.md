# Drupal Forge Docker Publish Action

## Overview

This project provides GitHub Actions and workflows for building, publishing, and managing multi-arch Docker images for Drupal Forge templates. It supports Docker Hub and GHCR publishing, digest-based pushes, manifest creation, and robust builder fallback logic.

## Features

- Multi-arch Docker image builds (e.g., linux/amd64, linux/arm64)
- Digest-based image pushes and manifest creation
- Manifest reconciliation after all requested platform images are built
- Automatic fallback from Docker Buildx cloud builder to local docker-container builder
- MySQL service integration for post-build initialization
- File hash-based change detection to skip unnecessary builds
- Optional early workflow-run cancellation when hash is unchanged to stop slower emulated matrix jobs
- Modular composite actions for platform builds and manifest publishing
- Configurable base image
- Extendable Dockerfile via `.devpanel/Dockerfile` or a custom path
- Automated linting for Dockerfiles, YAML, and Markdown

## Reusable Workflow Usage

This section applies to the reusable workflow at `.github/workflows/docker-publish.yml`.

By default the workflow builds `linux/amd64` on `ubuntu-26.04` and `linux/arm64` on `ubuntu-26.04-arm`. Set `platforms` to a comma-separated list to change the targets. The first platform initializes the app; the others build in parallel and copy its initialized app root. After all requested platform images succeed, the workflow publishes one manifest containing exactly the requested platforms. Set `max_parallel` to limit the concurrent jobs in each remaining-architecture matrix.

The workflow caches each platform's files hash and immutable image digest, including platforms omitted from the current request, and retains the initialized first-platform image as an app-root source. Every requested platform is rebuilt if any requested image ID is missing or stale. If the hash is unchanged and every requested platform has a cached image ID, publishing is skipped. Set `reuse_cached_app_root: true` to use the saved initialized app root instead of running initialization again; if any requested image ID is missing or stale, every requested platform is still rebuilt using that saved app root. Push events always publish, including when a matching cache entry exists, and a successful push replaces the platform cache with fresh entries for the requested platforms.

Set `image_tag` to override the primary image tag (for example, `php-8.5`), and `additional_tags` to a space- or newline-separated list of extra tags (for example, `latest`). Without `image_tag`, the primary tag is the branch or tag name, and `latest` is also published on the default branch. When `image_tag` is set, `latest` is published only if it is listed in `additional_tags`. Architecture images use an architecture-specific suffix; hash caches and digest artifacts are keyed by the primary tag. Image tags must follow Docker's 1-128 character tag syntax, including any suffixes.

To publish several images from one caller, call the workflow from a matrix job with a distinct `image_repo` per entry. Runs targeting the same repository are serialized so manifest publication cannot race; architecture artifact names also include the effective repository, primary tag, run, and attempt. The repository defaults to the GitHub repository, and the tag defaults to the branch or tag name. Concurrency group names are case-insensitive, so repositories that differ only in case share a group. Do not add a caller concurrency group identical to the reusable workflow's group. A skip-triggered cancellation (only used when a build needs emulation) cancels the whole caller run, including other matrix entries.

The workflow selects native runners for `linux/amd64` and `linux/arm64`; other platforms use an x64 runner with emulation. The action uses `scripts/build-strategy.jq` and the actual `runner.arch` to detect emulation and attempts Docker Buildx Cloud when Docker Hub is used for a cross-architecture build.

The workflow cancels the run on an unchanged hash only when a remaining platform needs emulation, so initialization can stop a slow emulated sibling. The default platforms are native, so runs with an unchanged hash finish normally without cancellation.

The reusable workflow chooses the target registry automatically:

- If either `dockerhub_username` or `dockerhub_token` is missing, it uses GHCR.
- If both Docker Hub credentials are provided and the GitHub repo is public, it uses Docker Hub.
- If both Docker Hub credentials are provided and the GitHub repo is private, it uses Docker Hub only when the target Docker Hub repository already exists; otherwise it falls back to GHCR.

### Registry and permissions matrix

| Runtime condition | Selected registry | Registry-related caller permissions |
| --- | --- | --- |
| Missing `dockerhub_username` or `dockerhub_token` | GHCR | `contents: read`, `packages: write` |
| Public repo + Docker Hub credentials present | Docker Hub | None beyond your default workflow permissions |
| Private repo + Docker Hub credentials present + Docker Hub repo exists | Docker Hub | None beyond your default workflow permissions |
| Private repo + Docker Hub credentials present + Docker Hub repo does not exist | GHCR (fallback) | `contents: read`, `packages: write` |

### Docker Hub path

Use this when you want to publish to Docker Hub:

```yaml
jobs:
  build-and-push:
    permissions:
      actions: write  # Enables hash-cache cleanup and cancellation for emulated builds
      contents: read
    uses: drupalforge/docker_publish_action/.github/workflows/docker-publish.yml@main
    with:
      dockerhub_username: ${{ vars.DOCKERHUB_USERNAME }}
      image_repo: myorg/myimage
      files_to_hash: composer.lock package.json
      base_image: devpanel/php:8.5-base
    secrets:
      dockerhub_token: ${{ secrets.DOCKERHUB_TOKEN }}
      init_env: |
        {
          "OPENAI_KEY": ${{ toJSON(secrets.OPENAI_KEY) }},
          "SERVICE_TOKEN": ${{ toJSON(secrets.SERVICE_TOKEN) }}
        }
```

### GHCR path

Use this when you want to publish to GHCR. This path is selected when Docker Hub credentials are missing, or when a private GitHub repository does not have a pre-existing Docker Hub repository. The caller must grant package permissions:

```yaml
jobs:
  build-and-push:
    permissions:
      actions: write  # Enables hash-cache cleanup and cancellation for emulated builds
      contents: read
      packages: write
    uses: drupalforge/docker_publish_action/.github/workflows/docker-publish.yml@main
    with:
      image_repo: myorg/myimage
      files_to_hash: composer.lock package.json
      base_image: devpanel/php:8.5-base
    secrets:
      init_env: |
        {
          "OPENAI_KEY": ${{ toJSON(secrets.OPENAI_KEY) }},
          "SERVICE_TOKEN": ${{ toJSON(secrets.SERVICE_TOKEN) }}
        }
```

Keep this `permissions` block on the calling job whenever GHCR is a possible runtime outcome, including private repositories where Docker Hub credentials are present but the target Docker Hub repository does not already exist. The `actions: write` permission allows the workflow to delete old hash caches and, when an architecture uses emulation, cancel a run after a hash match. Without it, those operations cannot succeed, but their failure does not fail the workflow.

GHCR packages published from a workflow using `GITHUB_TOKEN` are automatically linked to the workflow repository. The platform action labels the pushed image with the source repository to support linking. A new package normally starts private, but a linked package can inherit the repository's access permissions unless the organization disables automatic inheritance. Check package settings and access before publishing sensitive images. Existing packages may need to be [connected to the repository manually](https://docs.github.com/en/packages/learn-github-packages/connecting-a-repository-to-a-package).

If your repository is in the [Drupal Forge](https://github.com/drupalforge) organization, there will be a _Docker build and push template_ on the Actions tab that sets this up for you.

### Initialization environment variables

Store values as individual repository secrets, such as `OPENAI_KEY` and `SERVICE_TOKEN`, and assemble the JSON object in the calling workflow. Each secret can then be updated independently, without maintaining a combined `INIT_ENV` secret:

```yaml
jobs:
  build-and-push:
    permissions:
      actions: write
      contents: read
      packages: write
    uses: drupalforge/docker_publish_action/.github/workflows/docker-publish.yml@main
    secrets:
      init_env: |
        {
          "OPENAI_KEY": ${{ toJSON(secrets.OPENAI_KEY) }},
          "SERVICE_TOKEN": ${{ toJSON(secrets.SERVICE_TOKEN) }},
          "SERVICE_URL": "https://example.com"
        }
```

Apply `toJSON` to each secret value, without adding quotes around the expression. This safely escapes quotes, backslashes, and other JSON characters, including those in a single-line Composer auth JSON secret. Include only the secrets needed for initialization; do not pass `toJSON(secrets)`, which would forward unrelated credentials. An unavailable secret can produce `null` through `toJSON`; null entries are treated as unset and retain the legacy fallback. Explicit empty strings still override the fallback.

For standalone composite action usage, pass it as an input instead:

```yaml
- uses: drupalforge/docker_publish_action@main
  with:
    init_env: |
      {
        "OPENAI_KEY": ${{ toJSON(secrets.OPENAI_KEY) }},
        "SERVICE_TOKEN": ${{ toJSON(secrets.SERVICE_TOKEN) }}
      }
```

An existing combined JSON secret is still supported via `init_env: ${{ secrets.INIT_ENV }}`. Pass it directly, without `toJSON`, to avoid encoding the entire object as a JSON string.

Omitting `init_env`, an empty input, and `{}` all add no variables. Otherwise, the input must be a single JSON object with string values (or null for unset variables) and variable names matching `[A-Za-z_][A-Za-z0-9_]*`. Empty strings and multiline values are allowed and preserved. JSON permits NUL characters when escaped as `\u0000`, but Unix environment variables cannot contain NUL, so those values are rejected. Invalid input reports the validation category without printing its contents.

Values are masked in subsequent workflow logs. They are passed over standard input to the `docker exec` process running `.devpanel/init.sh`, not to Docker builds, container startup, later dump commands, or the published image's environment. Caller variables override the default database variables for initialization.

The `dp_ai_virtual_key` and `composer_auth` workflow secrets and action inputs are deprecated but retained for compatibility. Reference the existing individual secrets in `init_env` under `DP_AI_VIRTUAL_KEY` and `COMPOSER_AUTH`, respectively. Each non-null key present in `init_env` takes precedence over its legacy input, including when its value is an empty string. If a key is absent or null, its legacy input remains the fallback. For example:

```yaml
secrets:
  init_env: |
    {
      "DP_AI_VIRTUAL_KEY": ${{ toJSON(secrets.DP_AI_VIRTUAL_KEY) }},
      "COMPOSER_AUTH": ${{ toJSON(secrets.COMPOSER_AUTH) }}
    }
```

Initialization scripts must not print transformed secrets or write secrets into files: filesystem changes made during initialization are included in the published image.

## Reusable Workflow Troubleshooting

### Runtime GHCR push/login failures

If GHCR push/login fails:

- Confirm the caller grants `packages: write` and `contents: read`.
- Confirm the run actually resolved to GHCR (credentials are missing, or private-repo Docker Hub existence check did not resolve to an existing repo).
- Confirm `image_repo` is set as `owner/repo` style input (the action applies the `ghcr.io/` prefix automatically).

## Composite Actions (Standalone Usage)

This section applies when you invoke the composite actions directly in your own workflow, rather than using the reusable workflow.

For detailed standalone manifest usage notes, see `manifest/README.md`.

### Platform Build Action (`action.yml`)

Builds a platform Docker image, runs post-build initialization, and outputs the image digest and file hash. Automatically falls back to local builder if cloud builder setup or cloud build execution fails.

**Inputs:**

- `dockerhub_username` (optional): Docker Hub username. If omitted (or if `dockerhub_token` is omitted), the action uses GHCR.
- `dockerhub_token` (optional): Docker Hub token. If omitted (or if `dockerhub_username` is omitted), the action uses GHCR.
- `image_repo` (optional): Docker Hub image repository (defaults to GitHub repository)
- `image_tag` (optional): Image tag (defaults to the branch or tag name)
- `files_to_hash` (optional): List of files to check for changes (default: `composer.lock`)
- `cached_hash` (optional): Legacy single-platform cached files hash for comparison
- `cached_platform_state` (optional): JSON cache state containing per-platform hashes and image digests
- `requested_platforms` (optional): JSON array of platforms that must all be current to skip publishing
- `build_platform` (optional): Target platform (e.g., `linux/amd64`, `linux/arm64`)
- `base_image` (optional): Base Docker image to build from (default: `devpanel/php:8.3-base`)
- `prepend_dockerfile_path` (optional): Path to a Dockerfile (relative to the app root) whose instructions are prepended before the base Dockerfile. Multi-stage builds with additional `FROM` stages are supported here. The file must not include a `# syntax=` directive. If omitted and `.devpanel/prepend.Dockerfile` exists in the app root, that file is prepended automatically.
- `dockerfile_path` (optional): Path to a Dockerfile (relative to the app root) whose instructions are appended to the base Dockerfile. This file can `COPY --from` stages defined in `prepend_dockerfile_path`. The file must not include a `# syntax=` directive (which must appear on line 1 of a Dockerfile). If omitted and `.devpanel/Dockerfile` exists in the app root, that file is appended automatically.
- `dp_ai_virtual_key` (optional, deprecated): DevPanel AI Virtual Key fallback. Use `DP_AI_VIRTUAL_KEY` in `init_env` instead.
- `composer_auth` (optional, deprecated): Composer auth JSON fallback for private package access. Use `COMPOSER_AUTH` in `init_env` instead.
- `init_env` (optional): JSON object of string environment variables available only to `.devpanel/init.sh` at runtime. See [Initialization environment variables](#initialization-environment-variables).
- `cancel_run_on_skip` (optional): Set to `true` to cancel the workflow run when the hash is unchanged (`skip=true`). Disabled by default. Requires `actions: write` on `GITHUB_TOKEN` when enabled.

**Outputs:**

- `hash`: Hash of the hashed files combined with the commit SHA
- `skip`: Skip manifest generation
- `image`: Image digest for this platform

The action sets `skip=true` only when every requested platform has the current files hash and a cached image digest. The reusable workflow rebuilds all requested platforms whenever an image is missing or stale. If the hash is unchanged and cached IDs exist for every requested platform, publishing is skipped regardless of whether the app root was initialized in the current run or loaded from the saved app-root image. Set `reuse_cached_app_root: true` on the reusable workflow to use that saved first-platform image's initialized app root instead of running initialization again; if any requested image is missing or stale, all requested platforms are rebuilt from that app root. Push events always publish, and the hash includes the commit SHA so a new commit always requires new images. If tags change without a new commit (for example, through repository variables or `workflow_dispatch` inputs), delete the cache entries whose keys start with `files-hash:<image repo>:<primary tag>:` before running the workflow. Delete them on the repository's Actions > Caches page or with `gh cache delete`. When `cancel_run_on_skip` is `true`, the action also attempts to cancel the current workflow run to stop sibling jobs in a matrix. Enable it only when a sibling builds on QEMU emulation and would otherwise run much longer; GitHub reports cancelled runs with a cancellation error annotation. For cancellation to succeed, the caller must grant `actions: write` permission to `GITHUB_TOKEN`. If that permission is missing, or if the runner does not provide the `gh` CLI, the action logs a warning and continues without failing the workflow.

### Manifest Action (`manifest/action.yml`)

Creates and pushes a multi-arch Docker manifest using digests from platform builds. Uses Docker Hub when Docker Hub credentials are provided, otherwise uses GHCR.

**Inputs:**

- `dockerhub_username` (optional): Docker Hub username. If omitted (or if `dockerhub_token` is omitted), the action uses GHCR.
- `dockerhub_token` (optional): Docker Hub token. If omitted (or if `dockerhub_username` is omitted), the action uses GHCR.
- `image_repo` (optional): Docker Hub image repository (defaults to GitHub repository)
- `image_tag` (optional): Primary image tag (defaults to the branch or tag name, in which case `latest` is also published on the default branch)
- `additional_tags` (optional): Space- or newline-separated additional image tags
- `manifest_images` (required): JSON map of platform labels to image digests

**Outputs:**

- None

## Configuration

- The platform action expects a MySQL service to be available in your workflow.
- Build arguments and default environment variables are set in the Dockerfile and actions; caller-defined initialization variables use `init_env`.
- Input and secret names must match between your workflow and the action.

## Lint Workflow

The repository includes a lint workflow (`.github/workflows/lint.yml`) that runs automatically on pushes to the `main` and `develop` branches, and on all pull requests, to validate:

- **Dockerfile** — checked with [Hadolint](https://github.com/hadolint/hadolint). Configuration is in `.hadolint.yaml`.
- **YAML files** — checked with [yamllint](https://yamllint.readthedocs.io/).
- **Markdown files** — checked with [markdownlint](https://github.com/DavidAnson/markdownlint). Configuration is in `.markdownlint.yaml`.
