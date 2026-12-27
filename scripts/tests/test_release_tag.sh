#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/resolve_release_tag.sh"
unset GITHUB_OUTPUT
WORKFLOW_OUTPUT="$(bash "$SCRIPT" workflow)"
[[ -z "$WORKFLOW_OUTPUT" ]]
[[ "$(bash "$SCRIPT" stable 1.2.3)" == "RELEASE_TAG=1.2.3" ]]
[[ "$(bash "$SCRIPT" stable v1.2.3)" == "RELEASE_TAG=v1.2.3" ]]
[[ "$(bash "$SCRIPT" prerelease v1.2.3-beta.1)" == "RELEASE_TAG=v1.2.3-beta.1" ]]

expect_failure() {
    if bash "$SCRIPT" "$@" >/dev/null 2>&1; then
        echo "Expected release tag validation to reject: $*" >&2
        exit 1
    fi
}

expect_failure stable v1.2.3-beta
expect_failure prerelease v1.2.3
expect_failure stable invalid
expect_failure typo v1.2.3
echo "Release tag validation tests passed"
