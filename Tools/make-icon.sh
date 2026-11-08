#!/bin/zsh
# Dựng Support/AppIcon.icns từ logo gốc docs/brand/logo-source.png (logo B2, ChatGPT vẽ).
# Chạy: ./Tools/make-icon.sh   (chỉ cần chạy lại khi đổi logo; build.sh / release.sh chép file .icns có sẵn)
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="${1:-docs/brand/logo-source.png}"
mkdir -p .build
swiftc -O -o .build/make-icon Tools/MakeIcon.swift
.build/make-icon "$SRC" docs/brand/AppIcon-1024.png
SET=.build/AppIcon.iconset
rm -rf "$SET"; mkdir -p "$SET"
for s in 16 32 128 256 512; do
  sips -z $s $s docs/brand/AppIcon-1024.png --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) docs/brand/AppIcon-1024.png --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o Support/AppIcon.icns
echo "✓ Support/AppIcon.icns"
