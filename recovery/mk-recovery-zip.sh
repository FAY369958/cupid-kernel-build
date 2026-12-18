#!/bin/bash
# 把编译出的 qca6490.ko 包成 recovery 可刷的 zip。
# 用法: bash recovery/mk-recovery-zip.sh <qca6490.ko路径> <输出zip>
# 包内只含 Wi-Fi 驱动, 不包含 boot.img / vendor_boot.img。
set -euo pipefail

KO=${1:?用法: mk-recovery-zip.sh <qca6490.ko> <输出zip>}
OUT=${2:?缺少输出路径}
HERE=$(cd "$(dirname "$0")" && pwd)

[ -s "$KO" ] || { echo "驱动文件不存在或为空: $KO"; exit 1; }
command -v zip >/dev/null || { echo "缺少 zip"; exit 1; }
command -v unzip >/dev/null || { echo "缺少 unzip"; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/META-INF/com/google/android" "$WORK/modules"
cp "$HERE/update-binary" "$WORK/META-INF/com/google/android/update-binary"
cp "$HERE/updater-script" "$WORK/META-INF/com/google/android/updater-script"
chmod 755 "$WORK/META-INF/com/google/android/update-binary"

# 设备上的文件名是 qca_cld3_qca6490.ko, 不是构建系统里的 qca6490.ko
cp "$KO" "$WORK/modules/qca_cld3_qca6490.ko"
( cd "$WORK/modules" && sha256sum qca_cld3_qca6490.ko > sha256sums.txt )

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
( cd "$WORK" && zip -q -r -X "$OUT" META-INF modules )

# 自检: 包结构、安装脚本、驱动一致性
unzip -t "$OUT" >/dev/null
unzip -l "$OUT" | grep -q 'META-INF/com/google/android/update-binary'
unzip -p "$OUT" modules/qca_cld3_qca6490.ko | sha256sum > "$WORK/inzip.sha"
sha256sum "$KO" | awk '{print $1"  -"}' > "$WORK/src.sha"
[ "$(awk '{print $1}' "$WORK/inzip.sha")" = "$(awk '{print $1}' "$WORK/src.sha")" ] || {
    echo "包内驱动与构建产物不一致"
    exit 1
}

echo "recovery 刷机包已生成: $OUT"
ls -l "$OUT"
unzip -l "$OUT"
