#!/bin/zsh
# Vẽ các nền chủ đề (Tools/ThemeBackgrounds.swift) thành video lặp 12 giây cho Resources/Backgrounds.
# Cần ffmpeg. Chạy: ./Tools/make-backgrounds.sh [tên…]   (không ghi tên = làm tất cả)
set -euo pipefail
cd "$(dirname "$0")/.."
BIN=.build/theme-backgrounds
mkdir -p .build
swiftc -O -o "$BIN" Tools/ThemeBackgrounds.swift
names=(snow-night santa christmas halloween sakura fireworks-tet waves)
(( $# )) && names=("$@")
for n in $names; do
  "$BIN" "$n" | ffmpeg -v error -y -f rawvideo -pix_fmt rgba -s 4340x120 -r 30 -i - \
    -vf "scale=2170:60:flags=lanczos+accurate_rnd+full_chroma_int,format=yuv420p" \
    -c:v libx264 -crf 18 -preset slow -movflags +faststart "Resources/Backgrounds/$n.mp4"
  ffmpeg -v error -y -ss 2 -i "Resources/Backgrounds/$n.mp4" -frames:v 1 "Resources/Backgrounds/$n.jpg"
  echo "✓ $n"
done
