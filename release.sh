#!/bin/zsh
# Đóng gói TouchBar Studio để phát hành: build universal (Apple Silicon + Intel), ký, đóng file .dmg.
#
#   ./release.sh 0.2          # phiên bản 0.2 → build/TouchBarStudio-0.2.dmg
#
# Có chứng chỉ "Developer ID Application" trong keychain thì ký bằng nó (hardened runtime) rồi gửi Apple
# công chứng khi có NOTARY_PROFILE (tạo một lần: xcrun notarytool store-credentials <tên> …).
# Không có thì ký ad-hoc: máy khác mở lần đầu phải bấm "Vẫn mở" trong Cài đặt → Quyền riêng tư & Bảo mật.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Support/Info.plist)}"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')}"
OUT=build/release
APP="$OUT/TouchBarStudio.app"
DMG="build/TouchBarStudio-$VERSION.dmg"

echo "▸ Build universal (arm64 + x86_64)"
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/TouchBarStudio"

echo "▸ Ghép app $VERSION ($BUILD_NUMBER)"
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
cp Support/Info.plist "$APP/Contents/"
cp -R Resources/Backgrounds "$APP/Contents/Resources/"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP/Contents/Info.plist"

if [[ -n "$SIGN_ID" ]]; then
  echo "▸ Ký bằng $SIGN_ID"
  codesign --force --options runtime --timestamp --entitlements Support/TouchBarStudio.entitlements --sign "$SIGN_ID" "$APP"
else
  echo "▸ Chưa có chứng chỉ Developer ID: ký ad-hoc"
  codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"

echo "▸ Đóng $DMG"
STAGE="$OUT/dmg"; mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname "TouchBar Studio $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"

if [[ -n "$SIGN_ID" ]]; then
  codesign --force --timestamp --sign "$SIGN_ID" "$DMG"
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    echo "▸ Gửi Apple công chứng"
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
  else
    echo "  (Bỏ qua công chứng: đặt NOTARY_PROFILE để gửi Apple)"
  fi
fi

echo "✓ $PWD/$DMG ($(du -h "$DMG" | cut -f1))"
