#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "${1:-.}" && pwd)"
FLAVOR="${2:?Usage: $0 <repository-root> <root-flavor>}"

case "$FLAVOR" in
    next)
        SOURCE="$ROOT/kernel-6.6/KernelSU-Next"
        LABEL="KernelSU-Next"
        ;;
    finasu)
        SOURCE="$ROOT/kernel-6.6/FinaSU"
        LABEL="FinaSU"
        ;;
    sukisu)
        SOURCE="$ROOT/kernel-6.6/SukiSU-Nova"
        LABEL="SukiSU-Nova"
        ;;
    kazesu)
        SOURCE="$ROOT/kernel-6.6/KernelSU"
        LABEL="KazeSU"
        ;;
    bakasu)
        SOURCE="$ROOT/kernel-6.6/BakaSU"
        LABEL="BakaSU"
        ;;
    *)
        echo "Unknown root flavor: $FLAVOR" >&2
        exit 2
        ;;
esac

[[ -d "$SOURCE/.git" ]] || {
    echo "Root source is not a Git checkout: $SOURCE" >&2
    exit 1
}

COMMIT="$(git -C "$SOURCE" rev-parse HEAD)"
VERSION_NAME="$(git -C "$SOURCE" describe --tags --always)"
VERSION_COMMIT="$COMMIT"
VERSION_BRANCH=checkout

case "$FLAVOR" in
    next)
        COUNT="$(git -C "$SOURCE" rev-list --count HEAD)"
        VERSION=$((30000 + COUNT))
        ;;
    finasu)
        COUNT="$(git -C "$SOURCE" rev-list --count HEAD)"
        VERSION=$((30000 + COUNT))
        ;;
    sukisu)
        VERSION_FILE="$SOURCE/kernel/kbuild-config/version.mk"
        [[ -f "$VERSION_FILE" ]] || {
            echo "SukiSU version configuration is missing: $VERSION_FILE" >&2
            exit 1
        }
        BASE="$(sed -nE 's/^[[:space:]]*VERSION_BASE[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' "$VERSION_FILE" | head -n1)"
        OFFSET="$(sed -nE 's/^[[:space:]]*VERSION_OFFSET[[:space:]]*:?=[[:space:]]*(-?[0-9]+).*$/\1/p' "$VERSION_FILE" | head -n1)"
        BRANCH="$(sed -nE 's/^[[:space:]]*REPO_BRANCH[[:space:]]*:?=[[:space:]]*([A-Za-z0-9._/-]+).*$/\1/p' "$VERSION_FILE" | head -n1)"
        [[ "$BASE" =~ ^[0-9]+$ && "$OFFSET" =~ ^-?[0-9]+$ && -n "$BRANCH" ]] || {
            echo "Could not parse SukiSU version inputs from $VERSION_FILE" >&2
            exit 1
        }
        grep -Eq 'KSU_VERSION[[:space:]]*:?[[:space:]]*=.*VERSION_BASE.*LOCAL_COUNT.*VERSION_OFFSET' "$VERSION_FILE" || {
            echo "Unrecognized SukiSU version formula in $VERSION_FILE" >&2
            exit 1
        }
        git -C "$SOURCE" fetch --quiet --force origin \
            "+refs/heads/$BRANCH:refs/remotes/origin/$BRANCH"
        VERSION_REF="refs/remotes/origin/$BRANCH"
        COUNT="$(git -C "$SOURCE" rev-list --count "$VERSION_REF")"
        VERSION=$((BASE + COUNT + OFFSET))
        VERSION_NAME="$(git -C "$SOURCE" describe --tags --always "$VERSION_REF")"
        VERSION_COMMIT="$(git -C "$SOURCE" rev-parse "$VERSION_REF")"
        VERSION_BRANCH="$BRANCH"
        ;;
    kazesu)
        KBUILD="$SOURCE/kernel/Kbuild"
        MANAGER_BUILD="$SOURCE/manager/build.gradle.kts"
        [[ -f "$KBUILD" && -f "$MANAGER_BUILD" ]] || {
            echo "KazeSU kernel or Manager version source is missing" >&2
            exit 1
        }
        BASE="$(sed -nE 's/^[[:space:]]*VERSION_BASE[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' "$KBUILD" | head -n1)"
        OFFSET="$(sed -nE 's/^[[:space:]]*VERSION_OFFSET[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' "$KBUILD" | head -n1)"
        MAJOR="$(sed -nE 's/^[[:space:]]*val major = ([0-9]+).*$/\1/p' "$MANAGER_BUILD" | head -n1)"
        END="$(sed -nE 's/^[[:space:]]*val end = ([0-9]+).*$/\1/p' "$MANAGER_BUILD" | head -n1)"
        [[ "$BASE" =~ ^[0-9]+$ && "$OFFSET" =~ ^[0-9]+$ && "$MAJOR" =~ ^[0-9]+$ && "$END" =~ ^[0-9]+$ ]] || {
            echo "Could not parse KazeSU kernel and Manager version inputs" >&2
            exit 1
        }
        grep -Fq 'return major * 10000 + commitCount + end' "$MANAGER_BUILD" || {
            echo "Unrecognized KazeSU Manager version formula" >&2
            exit 1
        }
        [[ "$BASE" -eq "$((MAJOR * 10000))" && "$OFFSET" -eq "$END" ]] || {
            echo "KazeSU kernel and Manager version formulas do not agree" >&2
            exit 1
        }
        COUNT="$(git -C "$SOURCE" rev-list --count HEAD)"
        VERSION=$((BASE + COUNT + OFFSET))
        VERSION_NAME="$(git -C "$SOURCE" describe --tags --always --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)"
        if [[ "$VERSION_NAME" =~ ^[0-9a-f]{7,40}$ || -z "$VERSION_NAME" ]]; then
            VERSION_NAME="$(git -C "$SOURCE" tag --list 'v*' --sort=-version:refname | head -n1)"
            VERSION_NAME="${VERSION_NAME:-dev}"
        fi
        ;;
    bakasu)
        COUNT="$(git -C "$SOURCE" rev-list --count HEAD)"
        VERSION=$((30000 + COUNT + 700))
        ;;
esac

[[ "$VERSION" =~ ^[0-9]+$ ]] || {
    echo "Invalid resolved root manager version: $VERSION" >&2
    exit 1
}

printf 'ROOT_LABEL=%s\n' "$LABEL"
printf 'ROOT_VERSION=%s\n' "$VERSION"
printf 'ROOT_VERSION_NAME=%s\n' "$VERSION_NAME"
printf 'ROOT_COMMIT=%s\n' "$COMMIT"
printf 'ROOT_VERSION_COMMIT=%s\n' "$VERSION_COMMIT"
printf 'ROOT_VERSION_BRANCH=%s\n' "$VERSION_BRANCH"
