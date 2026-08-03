# Copyright (c) Meta Platforms, Inc. and affiliates.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

from __future__ import annotations

from contextlib import redirect_stdout
import importlib.util
from io import StringIO
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import unittest
from unittest import mock


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / ".github" / "workflows" / "release_prep.py"
SPEC = importlib.util.spec_from_file_location("release_prep", SCRIPT)
assert SPEC is not None and SPEC.loader is not None
release_prep = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(release_prep)


class ReleasePrepTest(unittest.TestCase):
    def test_reads_version_from_root_module_declaration(self) -> None:
        source = """
module(
    name = "rules_pyrefly",
    version = "1.2.3",
)

bazel_dep(
    name = "dependency",
    version = "9.9.9",
)
"""

        self.assertEqual(release_prep.module_version(source), "1.2.3")

    def test_requires_changelog_release_heading(self) -> None:
        release_prep.validate_changelog_version("## [1.2.3] - 2026-08-01\n", "1.2.3")
        with self.assertRaisesRegex(ValueError, "no release section for 1.2.3"):
            release_prep.validate_changelog_version("## [Unreleased]\n", "1.2.3")

    def test_archives_the_tag_instead_of_head(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            repository = Path(directory)
            self.run_git(repository, "init")
            self.run_git(repository, "config", "user.name", "Test")
            self.run_git(repository, "config", "user.email", "test@example.com")

            tracked = repository / "tracked.txt"
            tracked.write_text("tagged\n", encoding="utf-8")
            (repository / "MODULE.bazel").write_text(
                'module(\n    name = "rules_pyrefly",\n    version = "1.2.3",\n)\n',
                encoding="utf-8",
            )
            (repository / "CHANGELOG.md").write_text(
                "## [1.2.3] - 2026-08-01\n",
                encoding="utf-8",
            )
            self.run_git(repository, "add", ".")
            self.run_git(repository, "commit", "-m", "tagged")
            self.run_git(repository, "tag", "v1.2.3")

            tracked.write_text("head\n", encoding="utf-8")
            (repository / "MODULE.bazel").write_text(
                'module(\n    name = "rules_pyrefly",\n    version = "9.9.9",\n)\n',
                encoding="utf-8",
            )
            (repository / "CHANGELOG.md").write_text(
                "## [Unreleased]\n",
                encoding="utf-8",
            )
            self.run_git(repository, "commit", "-am", "head")

            output = StringIO()
            with (
                mock.patch.object(release_prep, "ROOT", repository),
                mock.patch.object(sys, "argv", [str(SCRIPT), "v1.2.3"]),
                redirect_stdout(output),
            ):
                release_prep.main()

            self.assertIn('version = "1.2.3"', output.getvalue())

            archive = repository / "rules_pyrefly-1.2.3.tar.gz"
            with tarfile.open(archive, "r:gz") as source:
                extracted = source.extractfile("rules_pyrefly-1.2.3/tracked.txt")
                assert extracted is not None
                self.assertEqual(extracted.read(), b"tagged\n")

    @staticmethod
    def run_git(repository: Path, *arguments: str) -> None:
        subprocess.run(
            ["git", *arguments],
            cwd=repository,
            check=True,
            stdout=subprocess.DEVNULL,
        )


if __name__ == "__main__":
    unittest.main()
