#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
DM_DIR="$ROOT/kernel/kernel_device_modules-6.6"
KSU="${KSU:-next}"
CLANG_DIR="${CLANG_DIR:-}"
JOBS="${JOBS:-$(nproc)}"
OUT_DIR="${OUT_DIR:-$ROOT/out}"
BUILD_OBJ="$OUT_DIR/obj"
DIST="$OUT_DIR/dist"
LOCALVERSION_SUFFIX="${LOCALVERSION_SUFFIX:-A146U-MAJESTY}"
CONFIG_ONLY="${CONFIG_ONLY:-0}"
GENERATE_MANIFEST="${GENERATE_MANIFEST:-0}"
LTO_MODE="${LTO_MODE:-default}"
MEMORY_PROFILE="${MEMORY_PROFILE:-default}"
STORAGE_PROFILE="${STORAGE_PROFILE:-default}"
NETWORK_PROFILE="${NETWORK_PROFILE:-default}"
DEBUGGING_PROFILE="${DEBUGGING_PROFILE:-default}"
PERFORMANCE_PROFILE="${PERFORMANCE_PROFILE:-balanced}"
FEATURE_DROIDSPACES="${FEATURE_DROIDSPACES:-false}"
FEATURE_ZRAM_WRITEBACK="${FEATURE_ZRAM_WRITEBACK:-true}"
FEATURE_IPV6_NAT_IPSET="${FEATURE_IPV6_NAT_IPSET:-false}"
FEATURE_SUSFS="${FEATURE_SUSFS:-true}"
FEATURE_NOMOUNT="${FEATURE_NOMOUNT:-false}"
FEATURE_TTL="${FEATURE_TTL:-false}"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

log() {
    printf '\n==> %s\n' "$*"
}

case "$KSU" in
    next)
        KSU_REPO="${KSU_REPO:-https://github.com/pershoot/KernelSU-Next.git}"
        KSU_BRANCH="${KSU_BRANCH:-dev}"
        KSU_DIRNAME="KernelSU-Next"
        KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"
        SOURCE_KIND=branch
        ;;
    finasu)
        KSU_REPO="${FINASU_REPO:-https://github.com/LyraVoid/FinaSU.git}"
        KSU_REF="${FINASU_REF:-}"
        KSU_DIRNAME="FinaSU"
        KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"
        SOURCE_KIND=release
        ;;
    sukisu)
        KSU_REPO="${SUKISU_REPO:-https://git.nya.shirkneko.top:20003/shirkneko/SukiSU.git}"
        KSU_BRANCH="${SUKISU_BRANCH:-builtin}"
        KSU_DIRNAME="SukiSU-Nova"
        KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"
        SOURCE_KIND=branch
        ;;
    kazesu)
        KSU_REPO="${KAZESU_REPO:-https://github.com/KazeSU/KazeSU.git}"
        KSU_BRANCH="${KAZESU_BRANCH:-main}"
        KSU_REF="${KAZESU_REF:-}"
        KSU_DIRNAME="KernelSU"
        KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"
        SOURCE_KIND=branch
        ;;
    bakasu)
        KSU_REPO="${BAKASU_REPO:-https://github.com/Baka-SU/BakaSU.git}"
        KSU_BRANCH="${BAKASU_BRANCH:-main}"
        KSU_REF="${BAKASU_REF:-}"
        KSU_DIRNAME="BakaSU"
        KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"
        SOURCE_KIND=branch
        ;;
    *)
        die "KSU must be next, finasu, sukisu, kazesu, or bakasu"
        ;;
esac

[[ -d "$KERNEL_DIR" && -d "$DM_DIR" ]] || die "SM-A146U kernel sources are incomplete"
[[ "$CONFIG_ONLY" == 0 || "$CONFIG_ONLY" == 1 ]] || die "CONFIG_ONLY must be 0 or 1"
[[ "$GENERATE_MANIFEST" == 0 || "$GENERATE_MANIFEST" == 1 ]] || die "GENERATE_MANIFEST must be 0 or 1"

if [[ -n "$CLANG_DIR" ]]; then
    [[ -x "$CLANG_DIR/bin/clang" ]] || die "clang is missing from $CLANG_DIR/bin"
    export PATH="$CLANG_DIR/bin:$PATH"
fi
command -v clang >/dev/null || die "clang not found; set CLANG_DIR"
command -v ld.lld >/dev/null || die "ld.lld not found"
command -v zip >/dev/null || die "zip not found"

resolve_source() {
    if [[ ! -d "$KSU_SRC/.git" ]]; then
        [[ ! -e "$KSU_SRC" ]] || die "Root source path exists but is not a Git checkout: $KSU_SRC"
        log "Cloning $KSU_REPO"
        git clone --quiet "$KSU_REPO" "$KSU_SRC"
    fi

    git -C "$KSU_SRC" remote set-url origin "$KSU_REPO"
    git -C "$KSU_SRC" fetch --quiet --force --tags origin

    if [[ "$SOURCE_KIND" == branch ]]; then
        git -C "$KSU_SRC" fetch --quiet --force origin "+refs/heads/$KSU_BRANCH:refs/remotes/origin/$KSU_BRANCH"
    fi

    if [[ -n "${KSU_REF:-}" ]]; then
        git -C "$KSU_SRC" checkout --quiet "$KSU_REF"
    elif [[ "$SOURCE_KIND" == branch ]]; then
        git -C "$KSU_SRC" checkout --quiet -B "$KSU_BRANCH" "refs/remotes/origin/$KSU_BRANCH"
    else
        local tag
        tag="$(git -C "$KSU_SRC" tag --list | grep -E '^v?[0-9]+(\.[0-9]+)*$' | sort -V | tail -n1)"
        [[ -n "$tag" ]] || die "No FinaSU release tag was found"
        git -C "$KSU_SRC" checkout --quiet "$tag"
    fi
}

resolve_source
ROOT_METADATA="$(bash "$ROOT/scripts/resolve_manager_version.sh" "$ROOT" "$KSU")"
ROOT_LABEL="$(sed -n 's/^ROOT_LABEL=//p' <<< "$ROOT_METADATA")"
ROOT_VERSION="$(sed -n 's/^ROOT_VERSION=//p' <<< "$ROOT_METADATA")"
ROOT_VERSION_NAME="$(sed -n 's/^ROOT_VERSION_NAME=//p' <<< "$ROOT_METADATA")"
ROOT_COMMIT="$(sed -n 's/^ROOT_COMMIT=//p' <<< "$ROOT_METADATA")"
ROOT_VERSION_COMMIT="$(sed -n 's/^ROOT_VERSION_COMMIT=//p' <<< "$ROOT_METADATA")"
ROOT_VERSION_BRANCH="$(sed -n 's/^ROOT_VERSION_BRANCH=//p' <<< "$ROOT_METADATA")"
[[ -n "$ROOT_LABEL" && -n "$ROOT_VERSION" && -n "$ROOT_COMMIT" &&
    -n "$ROOT_VERSION_COMMIT" && -n "$ROOT_VERSION_BRANCH" ]] || die "Root metadata resolution failed"
[[ "$ROOT_COMMIT" == "$(git -C "$KSU_SRC" rev-parse HEAD)" ]] || die "Manager metadata does not match the selected integration commit"

DRIVERS_MAKEFILE="$KERNEL_DIR/drivers/Makefile"
DRIVERS_KCONFIG="$KERNEL_DIR/drivers/Kconfig"
KSU_LINK="$KERNEL_DIR/drivers/kernelsu"
KSU_LINK_ADDED=0
MAKE_HOOK_ADDED=0
KCONFIG_HOOK_ADDED=0
DROIDSPACES_PATCHED=0
cleanup() {
    if [[ "$MAKE_HOOK_ADDED" == 1 ]]; then
        sed -i '\|^obj-$(CONFIG_KSU) += kernelsu/$|d' "$DRIVERS_MAKEFILE"
    fi
    if [[ "$KCONFIG_HOOK_ADDED" == 1 ]]; then
        sed -i '\|^source "drivers/kernelsu/Kconfig"$|d' "$DRIVERS_KCONFIG"
    fi
    if [[ "$KSU_LINK_ADDED" == 1 && -L "$KSU_LINK" && -d "$KSU_SRC/kernel" &&
        "$(readlink -f "$KSU_LINK")" == "$(readlink -f "$KSU_SRC/kernel")" ]]; then
        rm "$KSU_LINK"
    fi
    if [[ "$DROIDSPACES_PATCHED" == 1 ]]; then
        git -C "$ROOT" apply --reverse --unidiff-zero --directory=kernel-6.6 \
            "$ROOT/scripts/patches/droidspaces-fix-sysvipc-kabi-sm-a146u.patch"
    fi
}
trap cleanup EXIT

install_builtin() {
    [[ -d "$KSU_SRC/kernel" ]] || die "Root kernel integration is missing: $KSU_SRC/kernel"
    [[ ! -e "$KSU_LINK" && ! -L "$KSU_LINK" ]] || die "Existing drivers/kernelsu prevents safe root integration"
    ln -s "../$KSU_DIRNAME/kernel" "$KSU_LINK"
    KSU_LINK_ADDED=1
    if ! grep -Fxq 'obj-$(CONFIG_KSU) += kernelsu/' "$DRIVERS_MAKEFILE"; then
        printf 'obj-$(CONFIG_KSU) += kernelsu/\n' >> "$DRIVERS_MAKEFILE"
        MAKE_HOOK_ADDED=1
    fi
    if ! grep -Fxq 'source "drivers/kernelsu/Kconfig"' "$DRIVERS_KCONFIG"; then
        grep -q '^endmenu' "$DRIVERS_KCONFIG" || die "No endmenu found in drivers/Kconfig"
        sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"' "$DRIVERS_KCONFIG"
        KCONFIG_HOOK_ADDED=1
    fi
}

if [[ "$KSU" == finasu ]]; then
    [[ -f "$KSU_SRC/kernel/setup.sh" ]] ||
        die "FinaSU's supported built-in setup script was not found"

    [[ ! -e "$KSU_LINK" && ! -L "$KSU_LINK" ]] ||
        die "Existing drivers/kernelsu prevents safe FinaSU integration"

    if ! grep -Fxq 'obj-$(CONFIG_KSU) += kernelsu/' "$DRIVERS_MAKEFILE"; then
        MAKE_HOOK_ADDED=1
    fi
  fi

# ---------------------------------------------------------
# SUSFS integration
# ---------------------------------------------------------

if [[ "$FEATURE_SUSFS" == true ]]; then
    case "$KSU" in
        finasu|sukisu|next|bakasu)
            log "Preparing SUSFS for $KSU"

            bash "$ROOT/scripts/susfs/prepare_susfs.sh" \
                "$KERNEL_DIR" "$KSU_SRC" "$KSU"
            ;;

        kazesu)
            log "SUSFS skipped for KazeSU (unsupported integration)"
            ;;

        *)
            die "Unsupported root flavor for SUSFS: $KSU"
            ;;
    esac
fi

# ---------------------------------------------------------
# NoMount integration
# ---------------------------------------------------------

if [[ "$FEATURE_NOMOUNT" == true ]]; then
    log "Applying NoMount kernel integration"

    NOMOUNT_REF="${NOMOUNT_REF:-v2.3.1}"
    NOMOUNT_SETUP="$OUT_DIR/nomount-setup.sh"

    mkdir -p "$OUT_DIR"

    curl -fL --retry 3 \
        "https://raw.githubusercontent.com/maxsteeel/nomount/${NOMOUNT_REF}/kernel/setup.sh" \
        -o "$NOMOUNT_SETUP"

    chmod +x "$NOMOUNT_SETUP"

    (
        cd "$KERNEL_DIR"
        bash "$NOMOUNT_SETUP" "$NOMOUNT_REF"
    )

    [[ -f "$KERNEL_DIR/fs/nomount/Kconfig" ]] ||
        die "NoMount setup did not create fs/nomount/Kconfig"

    [[ -f "$KERNEL_DIR/fs/nomount/Makefile" ]] ||
        die "NoMount setup did not create fs/nomount/Makefile"

    [[ -L "$KERNEL_DIR/fs/nomount" ]] ||
        die "NoMount setup did not create the fs/nomount symlink"

    grep -q 'config NOMOUNT' "$KERNEL_DIR/fs/nomount/Kconfig" ||
        die "NoMount CONFIG_NOMOUNT definition was not found"

    log "NoMount integration source verified"
fi
    
    if [[ "$KSU" == finasu ]]; then
    if ! grep -Fxq 'source "drivers/kernelsu/Kconfig"' "$DRIVERS_KCONFIG"; then
        KCONFIG_HOOK_ADDED=1
    fi

    KSU_LINK_ADDED=1

    (
        cd "$KERNEL_DIR"
        FINASU_DIR="$KSU_SRC" "$KSU_SRC/kernel/setup.sh" --dir "$KSU_SRC"
    )
else
    install_builtin
fi
    fi
    KSU_LINK_ADDED=1
    (cd "$KERNEL_DIR" && FINASU_DIR="$KSU_SRC" "$KSU_SRC/kernel/setup.sh" --dir "$KSU_SRC")
else
    install_builtin
fi

if [[ "${FEATURE_DROIDSPACES:-false}" == true ]]; then
    PATCH="$ROOT/scripts/patches/droidspaces-fix-sysvipc-kabi-sm-a146u.patch"
    git -C "$ROOT" apply --check --unidiff-zero --directory=kernel-6.6 "$PATCH" ||
        die "Droidspaces SYSVIPC KABI patch does not apply to this SM-A146U source revision"
    git -C "$ROOT" apply --unidiff-zero --directory=kernel-6.6 "$PATCH"
    DROIDSPACES_PATCHED=1
fi

mkdir -p "$BUILD_OBJ" "$DIST"
ROOT_CONFIG="$BUILD_OBJ/root.config"
: > "$ROOT_CONFIG"
printf 'CONFIG_KSU=y\n' >> "$ROOT_CONFIG"
if grep -R -q -E '^(menu)?config[[:space:]]+SECURITY_DEFEX([[:space:]]|$)' \
    --include='Kconfig*' "$KERNEL_DIR" "$DM_DIR"; then
    printf '# CONFIG_SECURITY_DEFEX is not set\n' >> "$ROOT_CONFIG"
fi
if [[ "$KSU" == kazesu ]]; then
    printf 'CONFIG_KPM=y\n' >> "$ROOT_CONFIG"
fi

FEATURE_CONFIG="$BUILD_OBJ/optional-features.config"
bash "$ROOT/scripts/generate_optional_features_config.sh" "$FEATURE_CONFIG"

MAKE_ARGS=(
    -C "$KERNEL_DIR" O="$BUILD_OBJ"
    ARCH=arm64 LLVM=1 LLVM_IAS=1
    CROSS_COMPILE=aarch64-linux-gnu-
    KCFLAGS=-D__ANDROID_COMMON_KERNEL__
    "KCONFIG_EXT_PREFIX=$(realpath --relative-to="$KERNEL_DIR" "$DM_DIR")/"
    DEVICE_MODULES_REL_DIR="$DM_DIR"
    LOCALVERSION="-$LOCALVERSION_SUFFIX"
    "-j$JOBS"
)
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-build}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-sm-a146u}"

if [[ "$KSU" == sukisu || "$KSU" == kazesu ]]; then
    MAKE_ARGS+=("KSU_VERSION=$ROOT_VERSION")
fi
if [[ "$KSU" == finasu ]]; then
    MAKE_ARGS+=(KSU_REQUIRE_PREINIT=1 KSU_EXPECTED_SIZE2=0x02cc
        KSU_EXPECTED_HASH2=2d89b50aaf1db013c2b6738f973f48b62ea21a3a8d7216bfec3521065d448458
        KSU_SECOND_SIGNATURE_RELEASE=1)
fi

FRAGMENTS=(
    "$KERNEL_DIR/arch/arm64/configs/gki_defconfig"
    "$DM_DIR/arch/arm64/configs/mediatek-bazel_defconfig"
    "$DM_DIR/kernel/configs/mt6833_overlay.config"
    "$DM_DIR/kernel/configs/S96901AA1.config"
    "$ROOT_CONFIG"
    "$FEATURE_CONFIG"
)
for fragment in "${FRAGMENTS[@]}"; do
    [[ -f "$fragment" ]] || die "SM-A146U configuration input is missing: $fragment"
done

log "Generating SM-A146U kernel configuration"
KCONFIG_CONFIG="$BUILD_OBJ/.config" \
    "$KERNEL_DIR/scripts/kconfig/merge_config.sh" -m -O "$BUILD_OBJ" "${FRAGMENTS[@]}"
make "${MAKE_ARGS[@]}" olddefconfig

export LTO_MODE MEMORY_PROFILE STORAGE_PROFILE NETWORK_PROFILE DEBUGGING_PROFILE PERFORMANCE_PROFILE
export FEATURE_DROIDSPACES FEATURE_ZRAM_WRITEBACK FEATURE_IPV6_NAT_IPSET FEATURE_TTL
export FEATURE_SUSFS FEATURE_NOMOUNT
bash "$ROOT/scripts/verify_optional_features_config.sh" "$BUILD_OBJ/.config"
"$KERNEL_DIR/scripts/config" --file "$BUILD_OBJ/.config" --state KSU | grep -qx y ||
    die "Built-in root integration did not enable CONFIG_KSU"
if [[ "$KSU" == kazesu ]]; then
    "$KERNEL_DIR/scripts/config" --file "$BUILD_OBJ/.config" --state KPM | grep -qx y ||
        die "KazeSU requires CONFIG_KPM but Kconfig disabled it"
fi

cp "$BUILD_OBJ/.config" "$DIST/kernel.config"
cp "$BUILD_OBJ/.config" "$DIST/.config"
KERNEL_RELEASE="$(make -s --no-print-directory "${MAKE_ARGS[@]}" kernelrelease)"
[[ "$KERNEL_RELEASE" =~ ^[A-Za-z0-9._+-]+$ ]] || die "Invalid kernel release: $KERNEL_RELEASE"
printf '%s\n' "$KERNEL_RELEASE" > "$DIST/kernel.release"

ROOT_SLUG="${ROOT_LABEL// /-}"
ROOT_SLUG="${ROOT_SLUG//\//-}"
ZIP_NAME="SM-A146U-${ROOT_SLUG}-v${ROOT_VERSION}-BUILT-IN-${KERNEL_RELEASE}.zip"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    {
        printf 'root_label=%s\n' "$ROOT_LABEL"
        printf 'root_version=%s\n' "$ROOT_VERSION"
        printf 'root_commit=%s\n' "$ROOT_COMMIT"
        printf 'root_version_commit=%s\n' "$ROOT_VERSION_COMMIT"
        printf 'root_version_branch=%s\n' "$ROOT_VERSION_BRANCH"
        printf 'kernel_release=%s\n' "$KERNEL_RELEASE"
        printf 'zip_name=%s\n' "$ZIP_NAME"
    } >> "$GITHUB_OUTPUT"
fi

if [[ "$GENERATE_MANIFEST" == 1 ]]; then
    {
        printf 'Device: Samsung Galaxy A14 5G\n'
        printf 'Model: SM-A146U\n'
        printf 'Kernel source: %s\n' "$KERNEL_DIR"
        printf 'Kernel source version: %s\n' "$(sed -nE 's/^(VERSION|PATCHLEVEL|SUBLEVEL) = ([0-9]+)$/\2/p' "$KERNEL_DIR/Makefile" | paste -sd. -)"
        printf 'Kernel source commit: %s\n' "$(git -C "$ROOT" rev-parse HEAD)"
        printf 'Device modules revision: %s\n' "$(git -C "$ROOT" rev-parse HEAD)"
        printf 'Kernel release: %s\n' "$KERNEL_RELEASE"
        printf 'Configuration inputs (user mode): gki_defconfig, mediatek-bazel_defconfig, mt6833_overlay.config, S96901AA1.config\n'
        printf 'Root flavor: %s\n' "$ROOT_LABEL"
        printf 'Root manager version: %s (%s)\n' "$ROOT_VERSION" "$ROOT_VERSION_NAME"
        printf 'Root integration commit: %s\n' "$ROOT_COMMIT"
        printf 'Root manager version source: %s (%s)\n' "$ROOT_VERSION_BRANCH" "$ROOT_VERSION_COMMIT"
        printf 'Root integration: built-in\n'
        printf 'Performance profile: %s\n' "$PERFORMANCE_PROFILE"
        printf 'LTO mode: %s\n' "$LTO_MODE"
        printf 'Memory profile: %s\n' "$MEMORY_PROFILE"
        printf 'Storage profile: %s\n' "$STORAGE_PROFILE"
        printf 'Network profile: %s\n' "$NETWORK_PROFILE"
        printf 'Debugging profile: %s\n' "$DEBUGGING_PROFILE"
        printf 'Droidspaces: %s\n' "$FEATURE_DROIDSPACES"
        printf 'ZRAM writeback: %s\n' "$FEATURE_ZRAM_WRITEBACK"
        printf 'IPv6 NAT ipset: %s\n' "$FEATURE_IPV6_NAT_IPSET"
        printf 'IPv4 TTL and IPv6 hoplimit: %s\n' "$FEATURE_TTL"
        printf 'SUSFS: %s\n' "$FEATURE_SUSFS"
        printf 'NoMount: %s\n' "$FEATURE_NOMOUNT"
        printf 'Toolchain: %s\n' "$(clang --version | head -n1)"
        printf 'Build host: %s\n' "$(uname -a)"
        printf 'Build date UTC: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        printf 'GitHub run: %s/%s\n' "${GITHUB_RUN_NUMBER:-local}" "${GITHUB_RUN_ATTEMPT:-local}"
        printf 'Configuration SHA256: %s\n' "$(sha256sum "$BUILD_OBJ/.config" | cut -d' ' -f1)"
        printf 'ZIP filename: %s\n' "$ZIP_NAME"
    } > "$DIST/build-manifest.txt"
fi

if [[ "$CONFIG_ONLY" == 1 ]]; then
    log "Config-only mode: validated configuration exported; compilation and packaging skipped"
    exit 0
fi

log "Building Image and Image.gz with $JOBS jobs"
make "${MAKE_ARGS[@]}" Image Image.gz

IMAGE="$BUILD_OBJ/arch/arm64/boot/Image"
IMAGE_GZ="$BUILD_OBJ/arch/arm64/boot/Image.gz"
[[ -s "$IMAGE" && -s "$IMAGE_GZ" ]] || die "Kernel image output is missing"
cp "$IMAGE" "$IMAGE_GZ" "$DIST/"
cp "$BUILD_OBJ/System.map" "$DIST/System.map"
if command -v lz4 >/dev/null; then
    lz4 -f -l -12 --favor-decSpeed "$DIST/Image" "$DIST/Image.lz4"
fi

AK3_DIR="$BUILD_OBJ/AnyKernel3"
if [[ ! -f "$AK3_DIR/tools/ak3-core.sh" ]]; then
    rm -rf "$AK3_DIR"
    git clone --depth=1 --quiet https://github.com/osm0sis/AnyKernel3.git "$AK3_DIR"
fi
rm -rf "$AK3_DIR/.git" "$AK3_DIR/.github" "$AK3_DIR/modules" \
    "$AK3_DIR/patch" "$AK3_DIR/ramdisk" "$AK3_DIR/README.md"
cp "$ROOT/scripts/anykernel/anykernel.sh" "$AK3_DIR/anykernel.sh"
cp "$DIST/Image" "$AK3_DIR/Image"
(cd "$AK3_DIR" && zip -qr "$DIST/$ZIP_NAME" . -x '*.placeholder')
unzip -tq "$DIST/$ZIP_NAME" >/dev/null || die "AnyKernel ZIP integrity check failed"
unzip -l "$DIST/$ZIP_NAME" | grep -Eq '[[:space:]]Image$' ||
    die "AnyKernel ZIP does not contain the compiled Image"

log "Build and package complete: $ZIP_NAME"
