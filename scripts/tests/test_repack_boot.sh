#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/bin" "$WORK/out"

cat > "$WORK/bin/magiskboot" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
case "$1" in
    unpack)
        [[ -s "$3" ]]
        printf 'stock-kernel\n' > kernel
        ;;
    repack)
        cp kernel "$3"
        ;;
    *)
        exit 2
        ;;
esac
MOCK
cat > "$WORK/bin/lz4" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ "$1" == -d && "$2" == -f ]]
cp "$3" "$4"
MOCK
chmod +x "$WORK/bin/magiskboot" "$WORK/bin/lz4"

printf 'stock-image\n' > "$WORK/stock.img"
cp "$WORK/stock.img" "$WORK/stock.img.lz4"
printf 'replacement-kernel\n' > "$WORK/Image"

PATH="$WORK/bin:$PATH" bash "$ROOT/scripts/repack_boot.sh" \
    "$WORK/stock.img" "$WORK/Image" "$WORK/out/img"
PATH="$WORK/bin:$PATH" bash "$ROOT/scripts/repack_boot.sh" \
    "$WORK/stock.img.lz4" "$WORK/Image" "$WORK/out/lz4"

for format in img lz4; do
    cmp "$WORK/Image" "$WORK/out/$format/boot.img"
    tar -tf "$WORK/out/$format/boot.tar" | grep -qx boot.img
    tar -xOf "$WORK/out/$format/boot.tar" boot.img | cmp - "$WORK/Image"
done

echo "Stock .img and .img.lz4 repack paths passed with test doubles"
