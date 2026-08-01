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

"""Repository rules for Pyrefly release toolchains."""

_DEFAULT_PYREFLY_BASE_URL = (
    "https://github.com/facebook/pyrefly/releases/download/{version}"
)

_DEFAULT_PLATFORMS = [
    struct(
        name = "linux_x86_64",
        asset = "pyrefly-linux-x86_64-musl.tar.gz",
        executable = "pyrefly",
        constraints = [
            "@platforms//os:linux",
            "@platforms//cpu:x86_64",
        ],
    ),
    struct(
        name = "linux_arm64",
        asset = "pyrefly-linux-arm64-musl.tar.gz",
        executable = "pyrefly",
        constraints = [
            "@platforms//os:linux",
            "@platforms//cpu:aarch64",
        ],
    ),
    struct(
        name = "macos_x86_64",
        asset = "pyrefly-macos-x86_64.tar.gz",
        executable = "pyrefly",
        constraints = [
            "@platforms//os:macos",
            "@platforms//cpu:x86_64",
        ],
    ),
    struct(
        name = "macos_arm64",
        asset = "pyrefly-macos-arm64.tar.gz",
        executable = "pyrefly",
        constraints = [
            "@platforms//os:macos",
            "@platforms//cpu:aarch64",
        ],
    ),
    struct(
        name = "windows_x86_64",
        asset = "pyrefly-windows-x86_64.zip",
        executable = "pyrefly.exe",
        constraints = [
            "@platforms//os:windows",
            "@platforms//cpu:x86_64",
        ],
    ),
    struct(
        name = "windows_arm64",
        asset = "pyrefly-windows-arm64.zip",
        executable = "pyrefly.exe",
        constraints = [
            "@platforms//os:windows",
            "@platforms//cpu:aarch64",
        ],
    ),
]

def pyrefly_release_binary_repo_name(platform_name):
    return "pyrefly_" + platform_name

def pyrefly_release_platform_metadata(platform):
    return {
        "constraints": platform.constraints,
        "executable": platform.executable,
        "name": platform.name,
    }

def _join_url(base_url, asset):
    if base_url.endswith("/"):
        return base_url + asset
    return base_url + "/" + asset

def _release_url(version, asset, base_url):
    if base_url:
        return _join_url(base_url, asset)
    return _join_url(
        _DEFAULT_PYREFLY_BASE_URL.format(version = version),
        asset,
    )

def _pyrefly_release_binary_repo_impl(repository_ctx):
    archive_url = _release_url(
        repository_ctx.attr.version,
        repository_ctx.attr.asset,
        repository_ctx.attr.base_url,
    )

    repository_ctx.download_and_extract(
        output = ".",
        sha256 = repository_ctx.attr.sha256,
        url = archive_url,
    )
    repository_ctx.file(
        "BUILD.bazel",
        """exports_files(["{executable}"], visibility = ["//visibility:public"])
""".format(executable = repository_ctx.attr.executable),
    )

pyrefly_release_binary_repo = repository_rule(
    implementation = _pyrefly_release_binary_repo_impl,
    attrs = {
        "asset": attr.string(mandatory = True),
        "base_url": attr.string(),
        "executable": attr.string(mandatory = True),
        "sha256": attr.string(mandatory = True),
        "version": attr.string(mandatory = True),
    },
    doc = "Download and expose one Pyrefly release binary.",
)

def _toolchain_target(platform):
    return """toolchain(
    name = "{name}",
    exec_compatible_with = {constraints},
    toolchain = "//internal:{name}_impl",
    toolchain_type = "@rules_pyrefly//pyrefly:toolchain_type",
)
""".format(
        constraints = repr(platform["constraints"]),
        name = platform["name"],
    )

def _toolchain_impl_target(platform):
    return """pyrefly_toolchain(
    name = "{name}_impl",
    pyrefly = "@{repo}//:{executable}",
)
""".format(
        executable = platform["executable"],
        name = platform["name"],
        repo = pyrefly_release_binary_repo_name(platform["name"]),
    )

def _pyrefly_toolchains_repo_impl(repository_ctx):
    platforms = json.decode(repository_ctx.attr.platforms_json)
    repository_ctx.file(
        "BUILD.bazel",
        """package(default_visibility = ["//visibility:public"])

{toolchains}""".format(
            toolchains = "\n".join([_toolchain_target(platform) for platform in platforms]),
        ),
    )
    repository_ctx.file(
        "internal/BUILD.bazel",
        """load("@rules_pyrefly//pyrefly:toolchain.bzl", "pyrefly_toolchain")

package(default_visibility = ["//visibility:public"])

{toolchains}""".format(
            toolchains = "\n".join([_toolchain_impl_target(platform) for platform in platforms]),
        ),
    )
    repository_ctx.file(
        "README.md",
        "Generated Pyrefly toolchains for version {}.\n".format(repository_ctx.attr.version),
    )

pyrefly_toolchains_repo = repository_rule(
    implementation = _pyrefly_toolchains_repo_impl,
    attrs = {
        "platforms_json": attr.string(mandatory = True),
        "version": attr.string(mandatory = True),
    },
    doc = "Generate Pyrefly toolchain registration targets.",
)

def pyrefly_release_platforms():
    return _DEFAULT_PLATFORMS
