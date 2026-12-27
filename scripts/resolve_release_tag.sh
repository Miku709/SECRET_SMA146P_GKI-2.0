#!/usr/bin/env bash
set -euo pipefail

MODE="${1:?Usage: $0 <workflow|prerelease|stable> [tag]}"
TAG="${2:-}"

case "$MODE" in
    workflow)
        [[ -z "$TAG" ]] || {
            echo "A release tag is not used in workflow artifact mode" >&2
            exit 1
        }
        exit 0
        ;;
    prerelease|stable) ;;
    *)
        echo "Invalid release mode: $MODE" >&2
        exit 1
        ;;
esac

[[ "$TAG" =~ ^v?[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z][0-9A-Za-z.-]*)?$ ]] || {
    echo "Invalid release tag '$TAG'; expected [v]MAJOR.MINOR.PATCH[-prerelease]" >&2
    exit 1
}

if [[ "$MODE" == prerelease && "$TAG" != *-* ]]; then
    echo "Prerelease mode requires a prerelease suffix in the custom tag" >&2
    exit 1
fi

if [[ "$MODE" == stable && "$TAG" == *-* ]]; then
    echo "Stable release tags cannot include a prerelease suffix" >&2
    exit 1
fi

printf 'RELEASE_TAG=%s\n' "$TAG" >> "${GITHUB_OUTPUT:-/dev/stdout}"
