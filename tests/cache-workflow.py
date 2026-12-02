import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest


WORKFLOW = Path(".github/workflows/docker-publish.yml").read_text()


def step_script(name):
    step = WORKFLOW.split(f"      - name: {name}\n", 1)[1]
    return textwrap.dedent(
        step.split("        run: |\n", 1)[1].split("        shell: bash", 1)[0]
    )


class CacheWorkflowTest(unittest.TestCase):
    def run_step(self, name, **env):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "output"
            subprocess.run(
                ["bash", "-eo", "pipefail", "-c", step_script(name)],
                env=dict(os.environ, GITHUB_OUTPUT=str(output), **env),
                check=True,
                capture_output=True,
            )
            return dict(line.split("=", 1) for line in output.read_text().splitlines())

    def test_hash_configuration_is_part_of_cache_identity(self):
        configs = ["composer.lock", "package.json", "composer.lock\npackage.json"]
        keys = []
        for config in configs:
            outputs = self.run_step(
                "Split platforms list",
                PLATFORMS="linux/amd64,linux/arm64",
                IMAGE_REPO="owner/image",
                FILES_TO_HASH=config,
            )
            self.assertEqual(
                outputs["hash_config"], hashlib.sha256(config.encode()).hexdigest()
            )
            keys.append(outputs["hash_config"])
        self.assertEqual(len(set(keys)), len(configs))

    def test_restore_and_save_use_same_registry_scoped_key(self):
        keys = [
            line.strip().removeprefix("key: ")
            for line in WORKFLOW.splitlines()
            if line.strip().startswith("key: files-hash:")
        ]
        self.assertEqual(len(keys), 2)
        self.assertEqual(keys[0], keys[1])
        prefix = keys[0].split(":${{ github.run_id }}", 1)[0] + ":"
        restore = WORKFLOW.split("          restore-keys: |\n", 1)[1].splitlines()[0].strip()
        self.assertEqual(restore, prefix)
        self.assertIn("'docker.io' || 'ghcr.io'", prefix)
        self.assertIn("needs.determine-platforms.outputs.hash_config", prefix)
        retrieve = WORKFLOW.split("  retrieve-files-hash:\n", 1)[1].split("    runs-on:", 1)[0]
        self.assertIn("determine-registry", retrieve)
        store = WORKFLOW.split("  store-files-hash:\n", 1)[1].split("    if:", 1)[0]
        self.assertIn("- determine-registry", store)

    def test_cached_hashes_cannot_skip_without_explicit_snapshot_reuse(self):
        state = {
            "app_root": {
                "commit": "commit", "hash": "old-hash",
                "platform": "linux/amd64", "image": "repo@sha256:1",
            },
            "platforms": {
                "linux/amd64": {"hash": "old-hash", "image": "repo@sha256:1"}
            },
        }
        for reuse in [False, True]:
            outputs = self.run_step(
                "Plan app-root reuse",
                CACHED_PLATFORM_STATE=json.dumps(state),
                PLATFORMS_JSON='["linux/amd64"]',
                COMMIT="commit",
                EVENT_NAME="workflow_dispatch",
                REUSE_CACHED_APP_ROOT=json.dumps(reuse),
            )
            self.assertEqual(outputs["reuse_app_root"], str(reuse).lower())
            self.assertEqual(outputs["skip_images"], str(reuse).lower())
            self.assertEqual(outputs["first_image"], state["app_root"]["image"] if reuse else "")
        for event, commit, platforms in [
            ("push", "commit", ["linux/amd64"]),
            ("workflow_dispatch", "new-commit", ["linux/amd64"]),
            ("workflow_dispatch", "commit", ["linux/amd64", "linux/arm64"]),
        ]:
            outputs = self.run_step(
                "Plan app-root reuse",
                CACHED_PLATFORM_STATE=json.dumps(state),
                PLATFORMS_JSON=json.dumps(platforms),
                COMMIT=commit,
                EVENT_NAME=event,
                REUSE_CACHED_APP_ROOT="true",
            )
            self.assertEqual(outputs["skip_images"], "false")

    def test_removed_platform_digest_survives_and_can_be_reused(self):
        state = {
            "app_root": {
                "commit": "commit", "hash": "hash",
                "platform": "linux/amd64", "image": "repo@sha256:1",
            },
            "platforms": {
                "linux/amd64": {"hash": "hash", "image": "repo@sha256:1"},
                "linux/arm64": {"hash": "hash", "image": "repo@sha256:2"},
            },
        }
        with tempfile.TemporaryDirectory() as directory:
            subprocess.run(
                ["bash", "-eo", "pipefail", "-c", step_script("Save new hash to cache file")],
                cwd=directory,
                env=dict(
                    os.environ,
                    CACHED_PLATFORM_STATE=json.dumps(state),
                    IMAGES_JSON='{"linux/amd64":"repo@sha256:1"}',
                    PLATFORMS_JSON='["linux/amd64"]',
                    HASH="hash", COMMIT="commit", REUSE_APP_ROOT="true", SKIP_IMAGES="true",
                ),
                check=True,
                capture_output=True,
            )
            saved = json.loads((Path(directory) / ".files_hash.cache").read_text())
        self.assertEqual(saved, state)
        outputs = self.run_step(
            "Plan app-root reuse",
            CACHED_PLATFORM_STATE=json.dumps(saved),
            PLATFORMS_JSON='["linux/amd64","linux/arm64"]',
            COMMIT="commit", EVENT_NAME="workflow_dispatch", REUSE_CACHED_APP_ROOT="true",
        )
        self.assertEqual(outputs["skip_images"], "true")


if __name__ == "__main__":
    unittest.main()
