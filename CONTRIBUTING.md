# Contributing to rules_pyrefly

We want to make contributing to this project as easy and transparent as
possible.

## Our Development Process

Development happens in the open on GitHub. We accept issues and pull requests
from the community, and internal changes are mirrored to this repository.

## Pull Requests

We actively welcome your pull requests.

1. Fork the repo and create your branch from `main`.
2. If you've added code that should be tested, add tests.
3. If you've changed behavior, update the documentation in `README.md` and
   `docs/`.
4. If the change is user-visible, add an entry under `Unreleased` in
   `CHANGELOG.md`.
5. Ensure the test suite passes:
   - `bazel build //...`
   - `bazel run @buildifier_prebuilt//:buildifier -- -mode=check -r .`
   - `python -m unittest discover -s tests -p "test_*.py"`
   - `python tests/verify_demo.py`
6. Make sure your code is formatted (`buildifier` for Starlark).
7. If you haven't already, complete the Contributor License Agreement ("CLA").

## Changelog and Releases

`CHANGELOG.md` is the source of truth for curated user-facing change history.
Add an entry in the same pull request that introduces the change. Use an
`Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, `Performance`, `Security`,
or `Experimental` heading, and link the public pull request or commit and
credit the contributor when applicable. Do not add entries for internal-only
changes, refactoring, formatting, tests, or CI unless they affect users.

To prepare a release:

1. Choose the release version.
2. Set the same version in the root `MODULE.bazel`.
3. Move the relevant `Unreleased` entries into a `## [X.Y.Z] - YYYY-MM-DD`
   section, leaving an empty `Unreleased` section above it.
4. Update the comparison links at the bottom of `CHANGELOG.md`.
5. Land these changes before creating the annotated `vX.Y.Z` tag.

Pushing the tag runs the release workflow. The workflow verifies that the tag,
`MODULE.bazel`, and changelog version agree, lets GitHub generate the release
notes, and publishes the release to the Bazel Central Registry.

## Contributor License Agreement ("CLA")

In order to accept your pull request, we need you to submit a CLA. You only need
to do this once to work on any of Meta's open source projects.

Complete your CLA here: <https://code.facebook.com/cla>

## Issues

We use GitHub issues to track public bugs. Please ensure your description is
clear and has sufficient instructions to be able to reproduce the issue.

Meta has a [bounty program](https://www.facebook.com/whitehat/) for the safe
disclosure of security bugs. In those cases, please go through the process
outlined on that page and do not file a public issue.

## License

By contributing to rules_pyrefly, you agree that your contributions will be
licensed under the [LICENSE](LICENSE) file in the root directory of this source
tree.
