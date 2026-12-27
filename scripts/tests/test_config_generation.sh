#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
DM_DIR="$ROOT/kernel/kernel_device_modules-6.6"
WORK="$(mktemp -d)"
PATCH="$ROOT/scripts/patches/droidspaces-fix-sysvipc-kabi-sm-a146u.patch"
PATCH_APPLIED=0
trap 'if [[ "$PATCH_APPLIED" == 1 ]]; then git -C "$ROOT" apply --reverse --unidiff-zero --directory=kernel-6.6 "$PATCH"; fi; rm -rf "$WORK"' EXIT

BASE_FRAGMENTS=(
    "$KERNEL_DIR/arch/arm64/configs/gki_defconfig"
    "$DM_DIR/arch/arm64/configs/mediatek-bazel_defconfig"
    "$DM_DIR/kernel/configs/mt6833_overlay.config"
    "$DM_DIR/kernel/configs/S96901AA1.config"
)
for fragment in "${BASE_FRAGMENTS[@]}"; do
    [[ -f "$fragment" ]] || { echo "Missing SM-A146U baseline config: $fragment" >&2; exit 1; }
done

make_olddefconfig() {
    local out="$1"
    local args=(
        -s -C "$KERNEL_DIR" "O=$out" ARCH=arm64
        "KCONFIG_EXT_PREFIX=$(realpath --relative-to="$KERNEL_DIR" "$DM_DIR")/"
        "DEVICE_MODULES_REL_DIR=$DM_DIR"
    )
    if command -v clang >/dev/null && command -v ld.lld >/dev/null &&
        command -v llvm-ar >/dev/null && command -v llvm-nm >/dev/null; then
        args+=(LLVM=1)
    else
        args+=(CC=gcc)
    fi
    make "${args[@]}" olddefconfig
}

make_base() {
    local out="$WORK/base"
    mkdir -p "$out"
    KCONFIG_CONFIG="$out/.config" \
        "$KERNEL_DIR/scripts/kconfig/merge_config.sh" -m -O "$out" "${BASE_FRAGMENTS[@]}" >/dev/null
    make_olddefconfig "$out"
    printf '%s\n' "$out/.config"
}

BASE_CONFIG="$(make_base)"
[[ "$("$KERNEL_DIR/scripts/config" --file "$BASE_CONFIG" --state SEC_INPUT_BOOSTER)" == m ]] ||
    { echo "SM-A146U user-mode configuration lost Samsung's input booster selection" >&2; exit 1; }
KERNEL_RELEASE="$(make -s --no-print-directory -C "$KERNEL_DIR" \
    "O=$(dirname "$BASE_CONFIG")" ARCH=arm64 \
    "KCONFIG_EXT_PREFIX=$(realpath --relative-to="$KERNEL_DIR" "$DM_DIR")/" \
    "DEVICE_MODULES_REL_DIR=$DM_DIR" LOCALVERSION=-A146U-MAJESTY kernelrelease)"
[[ "$KERNEL_RELEASE" =~ ^[A-Za-z0-9._+-]+$ ]] ||
    { echo "Kernel release output is not a single filename-safe value: $KERNEL_RELEASE" >&2; exit 1; }

make_case() {
    local name="$1"
    shift
    local out="$WORK/$name"
    mkdir -p "$out"
    env "$@" bash "$ROOT/scripts/generate_optional_features_config.sh" "$out/features.config" >/dev/null
    KCONFIG_CONFIG="$out/.config" \
        "$KERNEL_DIR/scripts/kconfig/merge_config.sh" -m -O "$out" "$BASE_CONFIG" "$out/features.config" >/dev/null
    make_olddefconfig "$out"
    env "$@" bash "$ROOT/scripts/verify_optional_features_config.sh" "$out/.config"
    printf '%s\n' "$out/.config"
}

NONE_CONFIG="$(make_case none PERFORMANCE_PROFILE=none FEATURE_DROIDSPACES=false FEATURE_ZRAM_WRITEBACK=false FEATURE_IPV6_NAT_IPSET=false FEATURE_TTL=false)"
BALANCED_CONFIG="$(make_case balanced PERFORMANCE_PROFILE=balanced FEATURE_DROIDSPACES=false FEATURE_ZRAM_WRITEBACK=true FEATURE_IPV6_NAT_IPSET=false FEATURE_TTL=false)"
PERFORMANCE_CONFIG="$(make_case performance PERFORMANCE_PROFILE=performance FEATURE_DROIDSPACES=false FEATURE_ZRAM_WRITEBACK=true FEATURE_IPV6_NAT_IPSET=false FEATURE_TTL=false)"

[[ "$(sha256sum "$NONE_CONFIG" | cut -d' ' -f1)" != "$(sha256sum "$BALANCED_CONFIG" | cut -d' ' -f1)" ]] ||
    { echo "Balanced profile did not change the SM-A146U baseline config" >&2; exit 1; }
[[ "$(sha256sum "$NONE_CONFIG" | cut -d' ' -f1)" != "$(sha256sum "$PERFORMANCE_CONFIG" | cut -d' ' -f1)" ]] ||
    { echo "Performance profile did not change the SM-A146U baseline config" >&2; exit 1; }
[[ "$(sha256sum "$BALANCED_CONFIG" | cut -d' ' -f1)" != "$(sha256sum "$PERFORMANCE_CONFIG" | cut -d' ' -f1)" ]] ||
    { echo "Balanced and Performance profiles produced identical configurations" >&2; exit 1; }

git -C "$ROOT" apply --check --unidiff-zero --directory=kernel-6.6 "$PATCH"
git -C "$ROOT" apply --unidiff-zero --directory=kernel-6.6 "$PATCH"
PATCH_APPLIED=1

LTO_MODE=default
if command -v clang >/dev/null && command -v ld.lld >/dev/null &&
    command -v llvm-ar >/dev/null && command -v llvm-nm >/dev/null; then
    LTO_MODE=thin
else
    echo "Clang/LLD unavailable; validating non-LTO config options only" >&2
fi

# SUSFS disabled fragment
SUSFS_OFF="$WORK/susfs-off.config"

env KSU=next FEATURE_SUSFS=false FEATURE_NOMOUNT=false \
    bash "$ROOT/scripts/generate_optional_features_config.sh" \
    "$SUSFS_OFF" >/dev/null

grep -Fxq '# CONFIG_KSU_SUSFS is not set' "$SUSFS_OFF" ||
    { echo "SUSFS disable selection was not generated" >&2; exit 1; }

# NoMount enabled fragment
NOMOUNT_ON="$WORK/nomount-on.config"

env KSU=next FEATURE_SUSFS=true FEATURE_NOMOUNT=true \
    bash "$ROOT/scripts/generate_optional_features_config.sh" \
    "$NOMOUNT_ON" >/dev/null

grep -Fxq 'CONFIG_NOMOUNT=y' "$NOMOUNT_ON" ||
    { echo "NoMount enable selection was not generated" >&2; exit 1; }

# BakaSU must reject SUSFS being disabled
if env KSU=bakasu FEATURE_SUSFS=false FEATURE_NOMOUNT=false \
    bash "$ROOT/scripts/generate_optional_features_config.sh" \
    "$WORK/bakasu-invalid.config" >/dev/null 2>&1; then
    echo "BakaSU incorrectly accepted SUSFS being disabled" >&2
    exit 1
fi

make_case all-options \
    LTO_MODE="$LTO_MODE" PERFORMANCE_PROFILE=performance \
    MEMORY_PROFILE=expanded STORAGE_PROFILE=expanded NETWORK_PROFILE=expanded \
    DEBUGGING_PROFILE=expanded FEATURE_DROIDSPACES=true \
    FEATURE_ZRAM_WRITEBACK=false FEATURE_IPV6_NAT_IPSET=true FEATURE_TTL=true >/dev/null

echo "SM-A146U baseline, profile, and optional-feature config tests passed"
