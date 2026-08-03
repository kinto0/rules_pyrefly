#!/usr/bin/env python3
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

"""Prepare the source archive and notes consumed by release_ruleset."""

from __future__ import annotations

import gzip
import os
from pathlib import Path
import re
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[2]
RULES_NAME = "rules_pyrefly"
TAG_PATTERN = re.compile(r"^v(?P<version>[0-9]+\.[0-9]+\.[0-9]+)$")


def tagged_file(repository: Path, tag: str, path: str) -> str:
    return subprocess.run(
        ["git", "show", f"{tag}:{path}"],
        cwd=repository,
        check=True,
        encoding="utf-8",
        stdout=subprocess.PIPE,
    ).stdout


def module_version(source: str) -> str:
    in_module_call = False
    version_prefix = 'version = "'
    version_suffix = '",'

    for line in source.splitlines():
        stripped = line.strip()
        if not in_module_call:
            in_module_call = stripped == "module("
            continue
        if stripped == ")":
            break
        if stripped.startswith(version_prefix) and stripped.endswith(version_suffix):
            return stripped.removeprefix(version_prefix).removesuffix(version_suffix)

    raise ValueError("Could not find version in the root module() declaration")


def validate_changelog_version(source: str, version: str) -> None:
    heading_prefix = f"## [{version}] - "
    if not any(line.startswith(heading_prefix) for line in source.splitlines()):
        raise ValueError(f"CHANGELOG.md has no release section for {version}")


def create_archive(repository: Path, path: Path, prefix: str, revision: str) -> None:
    archive = subprocess.run(
        ["git", "archive", "--format=tar", f"--prefix={prefix}/", revision],
        cwd=repository,
        check=True,
        stdout=subprocess.PIPE,
    ).stdout
    with path.open("wb") as output:
        with gzip.GzipFile(
            fileobj=output, mode="wb", filename="", mtime=0
        ) as compressed:
            compressed.write(archive)


def main() -> None:
    tag = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("GITHUB_REF_NAME", "")
    match = TAG_PATTERN.fullmatch(tag)
    if match is None:
        raise ValueError(f"Expected a release tag like v0.1.0, got: {tag}")

    version = match.group("version")
    declared_version = module_version(tagged_file(ROOT, tag, "MODULE.bazel"))
    if version != declared_version:
        raise ValueError(
            f"Tag version {version} does not match MODULE.bazel version "
            f"{declared_version}"
        )

    validate_changelog_version(tagged_file(ROOT, tag, "CHANGELOG.md"), version)
    prefix = f"{RULES_NAME}-{version}"
    create_archive(ROOT, ROOT / f"{prefix}.tar.gz", prefix, tag)

    print(
        f"""## Bzlmod

Add the following dependency to your `MODULE.bazel`:

```starlark
bazel_dep(name = "{RULES_NAME}", version = "{version}")
```"""
    )


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError, ValueError) as error:
        raise SystemExit(str(error)) from error
