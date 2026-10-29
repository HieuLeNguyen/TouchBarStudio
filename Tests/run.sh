#!/bin/zsh
# Chạy bộ kiểm thử: biên dịch mã nguồn app (trừ main.swift) cùng Tests/SelfTest.swift rồi chạy.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=.build/selftest
mkdir -p "$OUT"
SRC=(${(f)"$(ls Sources/TouchBarStudio/*.swift | grep -v '/main.swift$')"})
# Tên file chính phải là main.swift để chạy được mã cấp cao nhất
cp Tests/SelfTest.swift "$OUT/main.swift"
rm -f "$OUT/selftest"
if ! swiftc -swift-version 5 -O -o "$OUT/selftest" "$OUT/main.swift" "${SRC[@]}" 2> "$OUT/build.log"; then
  grep -E "error" "$OUT/build.log"; echo "❌ Biên dịch lỗi"; exit 1
fi
"$OUT/selftest"
