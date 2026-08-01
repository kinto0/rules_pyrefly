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

"""Bzlmod extension for rules_pyrefly."""

load(
    "//pyrefly/private:toolchain_repo.bzl",
    "pyrefly_release_binary_repo_name",
    "pyrefly_release_binary_repo",
    "pyrefly_release_platform_metadata",
    "pyrefly_release_platforms",
    "pyrefly_toolchains_repo",
)
load("//pyrefly/private:versions.bzl", "PYREFLY_RELEASES")

_LOWERCASE_HEX_DIGITS = "0123456789abcdef"

def _module_label(module):
    return "root module" if module.is_root else "module {}".format(module.name)

def _dict_key_values(values):
    return ["{}={}".format(key, values[key]) for key in sorted(values.keys())]

def _is_sha256(value):
    if len(value) != 64:
        return False
    for index in range(64):
        if value[index] not in _LOWERCASE_HEX_DIGITS:
            return False
    return True

def _validate_sha256_assets(version, assets, source):
    for asset in sorted(assets.keys()):
        if not _is_sha256(assets[asset]):
            fail(
                "Invalid SHA-256 for Pyrefly version {} asset {} in {}. ".format(
                    version,
                    asset,
                    source,
                ) +
                "Expected exactly 64 lowercase hexadecimal characters.",
            )

def _supported_platforms_by_asset():
    result = {}
    for platform in pyrefly_release_platforms():
        result[platform.asset] = platform
    return result

def _validate_supported_assets(assets, source):
    supported = _supported_platforms_by_asset()
    unknown = []
    for asset in assets:
        if asset not in supported:
            unknown.append(asset)
    if unknown:
        fail(
            "Unsupported Pyrefly asset key(s) {} in {}. ".format(
                sorted(unknown),
                source,
            ) +
            "Supported asset keys: {}.".format(sorted(supported.keys())),
        )

def _request_from_tag(toolchain):
    return struct(
        base_url = toolchain.base_url,
        key = "{}\n{}\n{}".format(
            toolchain.version,
            toolchain.base_url,
            "\n".join(_dict_key_values(toolchain.sha256)),
        ),
        sha256 = toolchain.sha256,
        version = toolchain.version,
    )

def _request_description(request):
    parts = ["version = {}".format(request.version)]
    if request.base_url:
        parts.append("base_url = {}".format(request.base_url))
    if request.sha256:
        parts.append("sha256 assets = {}".format(sorted(request.sha256.keys())))
    return "{" + ", ".join(parts) + "}"

def _unique_requests(requests):
    result = []
    seen = {}
    for request in requests:
        if request.key not in seen:
            seen[request.key] = True
            result.append(request)
    return result

def _resolve_request(module_ctx):
    root_requests = []
    dependency_requests = []

    for module in module_ctx.modules:
        for toolchain in module.tags.toolchain:
            if not toolchain.version:
                fail("{} has pyrefly.toolchain(version = ...) with an empty version".format(
                    _module_label(module),
                ))
            request = _request_from_tag(toolchain)
            if module.is_root:
                root_requests.append(request)
            else:
                dependency_requests.append(request)

    root_requests = _unique_requests(root_requests)
    if len(root_requests) > 1:
        fail("The root module must declare at most one Pyrefly toolchain request; got {}".format(
            [_request_description(request) for request in root_requests],
        ))
    if root_requests:
        return root_requests[0]

    dependency_requests = _unique_requests(dependency_requests)
    if len(dependency_requests) > 1:
        fail(
            "Dependencies requested conflicting Pyrefly toolchain requests {}. ".format(
                [_request_description(request) for request in dependency_requests],
            ) +
            "Pin the version in the root module with pyrefly.toolchain(version = ...).",
        )
    if dependency_requests:
        return dependency_requests[0]

    fail(
        "No Pyrefly toolchain version was requested. " +
        "Add pyrefly.toolchain(version = ...) to MODULE.bazel.",
    )

def _add_assets(result, assets, base_url):
    for asset in assets:
        result[asset] = struct(
            base_url = base_url,
            sha256 = assets[asset],
        )

def _effective_assets(request):
    version = request.version
    result = {}

    if request.base_url and not request.sha256:
        fail(
            "pyrefly.toolchain(base_url = ...) requires sha256 = {...}. " +
            "Custom URLs must be pinned by caller-provided checksums.",
        )

    if version in PYREFLY_RELEASES:
        release = PYREFLY_RELEASES[version]
        curated_assets = release["assets"]
        _validate_supported_assets(curated_assets, "pyrefly/private/versions.bzl")
        _validate_sha256_assets(
            version,
            curated_assets,
            "pyrefly/private/versions.bzl",
        )
        _add_assets(result, curated_assets, release.get("base_url", ""))
    elif not request.sha256:
        fail(
            "Pyrefly version {} is not in the checked-in release metadata. ".format(version) +
            "Known versions: {}. ".format(sorted(PYREFLY_RELEASES.keys())) +
            "Add the release asset SHA-256 values to pyrefly/private/versions.bzl " +
            "or provide sha256 = {...} in pyrefly.toolchain(...).",
        )

    if request.sha256:
        _validate_supported_assets(
            request.sha256,
            "pyrefly.toolchain(sha256 = ...)",
        )
        _validate_sha256_assets(
            version,
            request.sha256,
            "pyrefly.toolchain(sha256 = ...)",
        )
        _add_assets(result, request.sha256, request.base_url)

    return result

def _platforms_for_assets(version, assets):
    platforms = []

    for platform in pyrefly_release_platforms():
        if platform.asset in assets:
            platforms.append(platform)

    if not platforms:
        fail(
            "Pyrefly toolchain request for version {} did not include checksums for any supported assets. ".format(
                version,
            ) +
            "Use asset filenames as sha256 keys, for example pyrefly-macos-arm64.tar.gz.",
        )

    return platforms

def _pyrefly_extension_impl(module_ctx):
    request = _resolve_request(module_ctx)
    version = request.version
    assets = _effective_assets(request)
    platforms = _platforms_for_assets(version, assets)

    for platform in platforms:
        asset = assets[platform.asset]
        pyrefly_release_binary_repo(
            name = pyrefly_release_binary_repo_name(platform.name),
            asset = platform.asset,
            base_url = asset.base_url,
            executable = platform.executable,
            sha256 = asset.sha256,
            version = version,
        )

    pyrefly_toolchains_repo(
        name = "pyrefly_toolchains",
        platforms_json = json.encode([
            pyrefly_release_platform_metadata(platform)
            for platform in platforms
        ]),
        version = version,
    )

pyrefly = module_extension(
    implementation = _pyrefly_extension_impl,
    tag_classes = {
        "toolchain": tag_class(
            attrs = {
                "base_url": attr.string(default = ""),
                "sha256": attr.string_dict(default = {}),
                "version": attr.string(mandatory = True),
            },
        ),
    },
)
