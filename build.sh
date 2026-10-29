#!/bin/zsh
# Build TouchBar Studio và đóng gói thành build/TouchBarStudio.app
set -euo pipefail
cd "$(dirname "$0")"

# Chứng chỉ ký cố định để macOS nhớ quyền (Trợ năng, Apple Events) qua các lần build.
# Đổi bằng biến môi trường SIGN_ID nếu muốn; "-" là ký ad-hoc.
SIGN_ID="${SIGN_ID:-BE319CF9F09C6BD26F2C795DB3BD7E378F7A60F9}"

swift build -c release
APP=build/TouchBarStudio.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/TouchBarStudio "$APP/Contents/MacOS/"
cp Support/Info.plist "$APP/Contents/"
# Nền có sẵn (video + ảnh xem trước)
cp -R Resources/Backgrounds "$APP/Contents/Resources/"
codesign --force --sign "$SIGN_ID" "$APP" 2>/dev/null \
  || codesign --force --sign - "$APP"
echo "Đã build: $PWD/$APP"

if [[ "${1:-}" == "run" ]]; then
  pkill -x TouchBarStudio 2>/dev/null && sleep 1 || true
  open "$APP"
fi
