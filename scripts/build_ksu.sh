#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
DM_DIR="$ROOT/kernel/kernel_device_modules-6.6"
KMI="android15-6.6"

KSU_VARIANT="${1:-${KSU_VARIANT:-}}"
case "$KSU_VARIANT" in
    sukisu)
        KSU_REPO="${KSU_REPO:-https://github.com/SukiSU-Ultra/SukiSU-Ultra.git}"
        KSU_REF="${KSU_REF:-v3.0.0}"
        KSU_DIRNAME="SukiSU-Ultra"
        ;;
    next)
        KSU_REPO="${KSU_REPO:-https://github.com/KernelSU-Next/KernelSU-Next.git}"
        KSU_REF="${KSU_REF:-v3.4.2}"
        KSU_DIRNAME="KernelSU-Next"
        ;;
    *)
        echo "Usage: $0 {sukisu|next}" >&2
        exit 2
        ;;
esac

CLANG_DIR="${CLANG_DIR:-}"
JOBS="${JOBS:-$(nproc)}"
OUT_DIR="${OUT_DIR:-$ROOT/out/$KSU_VARIANT}"
BUILD_OBJ="${BUILD_OBJ:-$OUT_DIR/obj}"
DIST="${DIST:-$OUT_DIR/dist}"
KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"
LOCALVERSION_SUFFIX="${LOCALVERSION_SUFFIX:-}"

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

if [[ -n "$CLANG_DIR" ]]; then
    [[ -x "$CLANG_DIR/bin/clang" ]] || die "No existe $CLANG_DIR/bin/clang"
    export PATH="$CLANG_DIR/bin:$PATH"
fi
command -v clang >/dev/null || die "clang not found; set CLANG_DIR"
command -v ld.lld >/dev/null || die "ld.lld not found; set CLANG_DIR"
command -v zip >/dev/null || die "zip not found"

log "Clang: $(clang --version | head -1)"
log "Root variant: $KSU_VARIANT ($KSU_REF)"

if [[ ! -d "$KSU_SRC/.git" ]]; then
    log "Cloning $KSU_DIRNAME"
    git clone --quiet "$KSU_REPO" "$KSU_SRC"
fi
git -C "$KSU_SRC" fetch --quiet --tags origin
git -C "$KSU_SRC" checkout --quiet "$KSU_REF"

if [[ -e "$KERNEL_DIR/drivers/kernelsu" || -L "$KERNEL_DIR/drivers/kernelsu" ]]; then
    die "$KERNEL_DIR/drivers/kernelsu already exists"
fi

DRIVERS_MAKEFILE="$KERNEL_DIR/drivers/Makefile"
DRIVERS_KCONFIG="$KERNEL_DIR/drivers/Kconfig"
MAKE_HOOK_ADDED=0
KCONFIG_HOOK_ADDED=0
cleanup_hooks() {
    if [[ "$MAKE_HOOK_ADDED" -eq 1 ]]; then
        sed -i '\|^obj-$(CONFIG_KSU) += kernelsu/$|d' "$DRIVERS_MAKEFILE"
    fi
    if [[ "$KCONFIG_HOOK_ADDED" -eq 1 ]]; then
        sed -i '\|^source "drivers/kernelsu/Kconfig"$|d' "$DRIVERS_KCONFIG"
    fi
    if [[ -L "$KERNEL_DIR/drivers/kernelsu" ]]; then
        rm "$KERNEL_DIR/drivers/kernelsu"
    fi
}
trap cleanup_hooks EXIT

ln -s "../$KSU_DIRNAME/kernel" "$KERNEL_DIR/drivers/kernelsu"
if ! grep -Fxq 'obj-$(CONFIG_KSU) += kernelsu/' "$DRIVERS_MAKEFILE"; then
    printf 'obj-$(CONFIG_KSU) += kernelsu/\n' >> "$DRIVERS_MAKEFILE"
    MAKE_HOOK_ADDED=1
fi
if ! grep -Fxq 'source "drivers/kernelsu/Kconfig"' "$DRIVERS_KCONFIG"; then
    grep -q '^endmenu' "$DRIVERS_KCONFIG" || die "Could not locate endmenu in drivers/Kconfig"
    sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"' "$DRIVERS_KCONFIG"
    KCONFIG_HOOK_ADDED=1
fi

MAKE_ARGS=(
    -C "$KERNEL_DIR" O="$BUILD_OBJ"
    ARCH=arm64 LLVM=1 LLVM_IAS=1
    CROSS_COMPILE=aarch64-linux-gnu-
    KCFLAGS=-D__ANDROID_COMMON_KERNEL__
    DEVICE_MODULES_REL_DIR="$DM_DIR"
    LOCALVERSION="$LOCALVERSION_SUFFIX"
    "-j$JOBS"
)
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-build}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-a14xm}"
mkdir -p "$BUILD_OBJ" "$DIST"

# Keep the repository's existing GKI and MT6833/A14 configuration inputs intact.
ROOT_CONFIG="$BUILD_OBJ/root.config"
printf 'CONFIG_KSU=y\n# CONFIG_SECURITY_DEFEX is not set\n' > "$ROOT_CONFIG"
FRAGMENTS=(
    "$KERNEL_DIR/arch/arm64/configs/gki_defconfig"
    "$DM_DIR/arch/arm64/configs/mediatek-bazel_defconfig"
    "$DM_DIR/kernel/configs/mt6833_overlay.config"
    "$DM_DIR/kernel/configs/S96901AA1.config"
    "$DM_DIR/kernel/configs/S96901AA1_debug.config"
    "$ROOT_CONFIG"
)

log "Generating variant .config from the existing A14 configuration fragments"
KCONFIG_CONFIG="$BUILD_OBJ/.config" \
    "$KERNEL_DIR/scripts/kconfig/merge_config.sh" -m -O "$BUILD_OBJ" "${FRAGMENTS[@]}"
make "${MAKE_ARGS[@]}" olddefconfig

check_cfg() {
    local got
    got=$("$KERNEL_DIR/scripts/config" --file "$BUILD_OBJ/.config" --state "$1")
    [[ "$got" == "$2" ]] || die "CONFIG_$1=$got (expected $2)"
}
check_cfg KSU y
check_cfg KPROBES y
check_cfg SECURITY_DEFEX n

log "Building Image and Image.gz with $JOBS jobs"
make "${MAKE_ARGS[@]}" Image Image.gz

IMAGE="$BUILD_OBJ/arch/arm64/boot/Image"
IMAGE_GZ="$BUILD_OBJ/arch/arm64/boot/Image.gz"
[[ -s "$IMAGE" ]] || die "Kernel Image was not generated"
[[ -s "$IMAGE_GZ" ]] || die "Kernel Image.gz was not generated"
cp "$IMAGE" "$IMAGE_GZ" "$DIST/"
cp "$BUILD_OBJ/.config" "$DIST/kernel.config"
cp "$BUILD_OBJ/System.map" "$DIST/System.map"
if command -v lz4 >/dev/null; then
    lz4 -f -l -12 --favor-decSpeed "$DIST/Image" "$DIST/Image.lz4"
fi

RELEASE="$(cat "$BUILD_OBJ/include/config/kernel.release")"
printf '%s\n' "$RELEASE" > "$DIST/kernel.release"

log "Packaging AnyKernel3"
AK3_DIR="$BUILD_OBJ/AnyKernel3"
if [[ ! -d "$AK3_DIR/.git" ]]; then
    git clone --depth=1 --quiet https://github.com/osm0sis/AnyKernel3.git "$AK3_DIR"
fi
rm -rf "$AK3_DIR/.git" "$AK3_DIR/.github" "$AK3_DIR/modules" \
    "$AK3_DIR/patch" "$AK3_DIR/ramdisk" "$AK3_DIR/README.md"
cp "$ROOT/scripts/anykernel/anykernel.sh" "$AK3_DIR/anykernel.sh"
cp "$DIST/Image" "$AK3_DIR/Image"
ZIP="$DIST/AK3-a14xm-${KSU_VARIANT}-${RELEASE}.zip"
(cd "$AK3_DIR" && zip -qr "$ZIP" . -x '*.placeholder')
unzip -tq "$ZIP" >/dev/null || die "AnyKernel3 archive validation failed"
unzip -l "$ZIP" | grep -Eq '[[:space:]]Image$' || die "AnyKernel3 archive does not contain Image"
[[ -s "$ZIP" ]] || die "AnyKernel3 archive was not generated"

log "Build and package complete: $RELEASE"
ls -lh "$DIST"
