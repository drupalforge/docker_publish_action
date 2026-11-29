import json
import os
import subprocess
import unittest


class InitEnvironmentTest(unittest.TestCase):
    def test_shell_exports_preserve_values_and_override_existing_environment(self):
        values = {
            "MULTILINE": "first\r\nsecond\n\n",
            "COMPOSER_AUTH": '{\n  "token": "quoted"\n}\n',
            "EMPTY": "",
            "SPECIAL": "'\"\\$() `printf injected >&2`\n# a=b",
            "DB_HOST": "custom\nhost",
            "DP_AI_VIRTUAL_KEY": "",
        }
        exports = subprocess.run(
            ["jq", "-r", "-L", "scripts", 'include "init-env"; init_env_exports'],
            input=json.dumps(values).encode(),
            capture_output=True,
            check=True,
        ).stdout.decode()
        program = "import json, os; print(json.dumps({k: os.environ[k] for k in " + repr(list(values)) + "}))"
        command = exports + '\nexec python3 -c "$TEST_PROGRAM"\n'
        result = subprocess.run(
            ["sh", "-s"],
            input=command.encode(),
            capture_output=True,
            check=True,
            env=dict(os.environ, DB_HOST="mysql", DP_AI_VIRTUAL_KEY="legacy", TEST_PROGRAM=program),
        )
        self.assertEqual(json.loads(result.stdout), values)
        self.assertEqual(result.stderr, b"")


if __name__ == "__main__":
    unittest.main()
