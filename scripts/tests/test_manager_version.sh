#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

REMOTE="$WORK/sukisu.git"
SOURCE="$WORK/source"
SUKISU="$WORK/repository/kernel-6.6/SukiSU-Nova"
git init --quiet --bare "$REMOTE"
git init --quiet -b main "$SOURCE"
git -C "$SOURCE" remote add origin "$REMOTE"

commit_fixture() {
    local message="$1" parent tree commit
    local args
    args=()
    parent="$(git -C "$SOURCE" rev-parse -q --verify HEAD || true)"
    tree="$(git -C "$SOURCE" write-tree)"
    [[ -z "$parent" ]] || args+=(-p "$parent")
    commit="$(
        GIT_AUTHOR_NAME="Config Test" GIT_AUTHOR_EMAIL="config-test@example.invalid" \
        GIT_COMMITTER_NAME="Config Test" GIT_COMMITTER_EMAIL="config-test@example.invalid" \
            git -C "$SOURCE" commit-tree "$tree" "${args[@]}" -m "$message"
    )"
    git -C "$SOURCE" update-ref HEAD "$commit"
}

mkdir -p "$SOURCE/kernel/kbuild-config"
cat > "$SOURCE/kernel/kbuild-config/version.mk" <<'EOF'
VERSION_BASE := 30000
VERSION_OFFSET := 17
REPO_BRANCH := main
KSU_VERSION := $(shell expr $(VERSION_BASE) + $(LOCAL_COUNT) + $(VERSION_OFFSET))
EOF
git -C "$SOURCE" add .
commit_fixture "Add SukiSU version inputs"
printf 'main history\n' > "$SOURCE/main-history"
git -C "$SOURCE" add main-history
commit_fixture "Advance manager branch"
git -C "$SOURCE" push --quiet origin main

git -C "$SOURCE" switch --quiet -c builtin
printf 'built-in integration\n' > "$SOURCE/builtin-integration"
git -C "$SOURCE" add builtin-integration
commit_fixture "Add built-in integration"
printf 'built-in history\n' > "$SOURCE/builtin-history"
git -C "$SOURCE" add builtin-history
commit_fixture "Advance built-in integration"
git -C "$SOURCE" push --quiet origin builtin
git --git-dir="$REMOTE" symbolic-ref HEAD refs/heads/builtin

mkdir -p "$(dirname "$SUKISU")"
git clone --quiet "$REMOTE" "$SUKISU"
METADATA="$(bash "$ROOT/scripts/resolve_manager_version.sh" "$WORK/repository" sukisu)"
MAIN_COMMIT="$(git -C "$SUKISU" rev-parse refs/remotes/origin/main)"
BUILTIN_COMMIT="$(git -C "$SUKISU" rev-parse HEAD)"

grep -Fxq 'ROOT_VERSION=30019' <<< "$METADATA"
grep -Fxq "ROOT_COMMIT=$BUILTIN_COMMIT" <<< "$METADATA"
grep -Fxq "ROOT_VERSION_COMMIT=$MAIN_COMMIT" <<< "$METADATA"
grep -Fxq 'ROOT_VERSION_BRANCH=main' <<< "$METADATA"
[[ "$MAIN_COMMIT" != "$BUILTIN_COMMIT" ]]

echo "SukiSU manager version branch and integration commit checks passed"
