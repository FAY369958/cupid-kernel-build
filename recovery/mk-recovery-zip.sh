#!/bin/bash
# 完整内核刷机包: boot.img + vendor_boot.img + qca6490.ko -> recovery zip
# 用法: bash recovery/mk-recovery-zip.sh <boot.img> <vendor_boot.img> <qca6490.ko> <输出zip>
set -euo pipefail

BOOT=${1:?用法: mk-recovery-zip.sh <boot.img> <vendor_boot.img> <qca6490.ko> <输出zip>}
VBOOT=${2:?缺少 vendor_boot.img}
KO=${3:?缺少 qca6490.ko}
OUT=${4:?缺少输出路径}
HERE=$(cd "$(dirname "$0")" && pwd)

for f in "$BOOT" "$VBOOT" "$KO"; do
    [ -s "$f" ] || { echo "文件不存在或为空: $f"; exit 1; }
done
command -v zip >/dev/null || { echo "缺少 zip"; exit 1; }
command -v unzip >/dev/null || { echo "缺少 unzip"; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/META-INF/com/google/android" "$WORK/images" "$WORK/modules"
cp "$HERE/update-binary" "$WORK/META-INF/com/google/android/update-binary"
cp "$HERE/updater-script" "$WORK/META-INF/com/google/android/updater-script"
chmod 755 "$WORK/META-INF/com/google/android/update-binary"

cp "$BOOT" "$WORK/images/boot.img"
cp "$VBOOT" "$WORK/images/vendor_boot.img"
# 设备上的文件名是 qca_cld3_qca6490.ko, 不是构建系统里的 qca6490.ko
cp "$KO" "$WORK/modules/qca_cld3_qca6490.ko"
( cd "$WORK/images" && sha256sum boot.img vendor_boot.img ../modules/qca_cld3_qca6490.ko > sha256sums.txt )

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
( cd "$WORK" && zip -q -r -X "$OUT" META-INF images modules )

# 自检: 结构完整、三件套都在、包内文件与构建产物逐一一致
unzip -t "$OUT" >/dev/null
unzip -l "$OUT" > "$WORK/list.txt"
for f in META-INF/com/google/android/update-binary images/boot.img images/vendor_boot.img modules/qca_cld3_qca6490.ko; do
    grep -q "$f" "$WORK/list.txt" || { echo "包内缺少 $f"; exit 1; }
done
for pair in "images/boot.img:$BOOT" "images/vendor_boot.img:$VBOOT" "modules/qca_cld3_qca6490.ko:$KO"; do
    inside="${pair%%:*}"
    src="${pair#*:}"
    a=$(unzip -p "$OUT" "$inside" | sha256sum | awk '{print $1}')
    b=$(sha256sum "$src" | awk '{print $1}')
    [ "$a" = "$b" ] || { echo "$inside 与构建产物不一致"; exit 1; }
done

echo "完整内核刷机包已生成: $OUT"
ls -l "$OUT"
unzip -l "$OUT"
