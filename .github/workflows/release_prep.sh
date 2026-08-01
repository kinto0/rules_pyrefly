#!/usr/bin/env bash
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

set -o errexit -o nounset -o pipefail

readonly RULES_NAME="rules_pyrefly"
readonly TAG="${1:-${GITHUB_REF_NAME:-}}"

if [[ ! "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Expected a release tag like v0.1.0, got: $TAG" >&2
  exit 1
fi

readonly VERSION="${TAG#v}"
readonly MODULE_VERSION="$(sed -n 's/^[[:space:]]*version = "\([^"]*\)",/\1/p' MODULE.bazel | head -n 1)"

if [[ "$VERSION" != "$MODULE_VERSION" ]]; then
  echo "Tag version $VERSION does not match MODULE.bazel version $MODULE_VERSION" >&2
  exit 1
fi

readonly PREFIX="${RULES_NAME}-${VERSION}"
readonly ARCHIVE="${PREFIX}.tar.gz"

git archive --format=tar --prefix="${PREFIX}/" HEAD | gzip -n > "$ARCHIVE"

cat <<EOF
## Bzlmod

Add the following dependency to your \`MODULE.bazel\`:

\`\`\`starlark
bazel_dep(name = "${RULES_NAME}", version = "${VERSION}")
\`\`\`
EOF
