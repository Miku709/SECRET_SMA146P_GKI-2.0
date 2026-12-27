#!/usr/bin/env bash
set -euo pipefail

[[ $# == 3 ]] || {
    echo "Usage: $0 <boot.img|boot.img.lz4> <Image> <output-directory>" >&2
    exit 2
}

STOCK="$(readlink -f "$1")"
IMAGE="$(readlink -f "$2")"
OUT="$(mkdir -p "$3" && readlink -f "$3")"
command -v magiskboot >/dev/null || { echo "magiskboot not found in PATH" >&2; exit 1; }
[[ -s "$STOCK" ]] || { echo "Stock boot image is missing or empty: $STOCK" >&2; exit 1; }
[[ -s "$IMAGE" ]] || { echo "Kernel Image is missing or empty: $IMAGE" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

case "$STOCK" in
    *.img.lz4)
        command -v lz4 >/dev/null || { echo "lz4 is required for .img.lz4 input" >&2; exit 1; }
        lz4 -d -f "$STOCK" boot.img >/dev/null
        ;;
    *.img)
        cp "$STOCK" boot.img
        ;;
    *)
        echo "Stock boot image must end in .img or .img.lz4" >&2
        exit 1
        ;;
esac

magiskboot unpack -h boot.img
[[ -s kernel ]] || { echo "Stock boot image has no kernel payload" >&2; exit 1; }
cp "$IMAGE" kernel
magiskboot repack boot.img new-boot.img
[[ -s new-boot.img ]] || { echo "magiskboot did not produce a repacked boot image" >&2; exit 1; }

cp new-boot.img "$OUT/boot.img"
(cd "$OUT" && tar -H ustar -cf boot.tar boot.img)
[[ -s "$OUT/boot.img" && -s "$OUT/boot.tar" ]] || { echo "Repacked boot artifacts are missing" >&2; exit 1; }
printf 'Generated %s and %s\n' "$OUT/boot.img" "$OUT/boot.tar"
