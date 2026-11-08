#!/bin/zsh
# Build Barlume và đóng gói thành build/Barlume.app
# (tên file thực thi và bundle id vẫn là TouchBarStudio để macOS giữ quyền đã cấp)
set -euo pipefail
cd "$(dirname "$0")"

# Chứng chỉ ký cố định để macOS nhớ quyền (Trợ năng, Apple Events) qua các lần build.
# Đổi bằng biến môi trường SIGN_ID nếu muốn; "-" là ký ad-hoc.
SIGN_ID="${SIGN_ID:-C2354FBAB54FF2208C45C28779D30A83CC898902}"

swift build -c release
APP=build/Barlume.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/TouchBarStudio "$APP/Contents/MacOS/"
cp Support/Info.plist "$APP/Contents/"
# Nền có sẵn (video + ảnh xem trước)
cp -R Resources/Backgrounds "$APP/Contents/Resources/"
# Ảnh hướng dẫn cài đặt từng bước (Tools/InstallGuide.swift vẽ)
cp -R Resources/Guide "$APP/Contents/Resources/"
cp Support/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign "$SIGN_ID" "$APP" 2>/dev/null \
  || codesign --force --sign - "$APP"
echo "Đã build: $PWD/$APP"

if [[ "${1:-}" == "run" ]]; then
  pkill -x TouchBarStudio 2>/dev/null && sleep 1 || true
  open "$APP"
fi
