#!/bin/zsh
# Đóng gói Barlume để phát hành: build universal (Apple Silicon + Intel), ký, đóng file .dmg.
#
#   ./release.sh 0.2          # phiên bản 0.2 → build/Barlume-0.2.dmg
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
APP="$OUT/Barlume.app"
DMG="build/Barlume-$VERSION.dmg"

echo "▸ Build universal (arm64 + x86_64)"
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/TouchBarStudio"

echo "▸ Ghép app $VERSION ($BUILD_NUMBER)"
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
cp Support/Info.plist "$APP/Contents/"
cp -R Resources/Backgrounds "$APP/Contents/Resources/"
# Ảnh hướng dẫn cài đặt từng bước (Tools/InstallGuide.swift vẽ)
cp -R Resources/Guide "$APP/Contents/Resources/"
cp Support/AppIcon.icns "$APP/Contents/Resources/"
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
# Cửa sổ .dmg có ảnh nền hướng dẫn kéo app vào Applications (và các bước cấp quyền sau khi cài),
# biểu tượng đặt sẵn hai bên mũi tên. Ảnh nền và .DS_Store do Tools/DMGLayout.swift tạo, không cần Finder.
VOLNAME="Barlume $VERSION"
STAGE="$OUT/dmg"; mkdir -p "$STAGE/.background"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
swiftc -O -o .build/dmg-layout Tools/DMGLayout.swift
# Hướng dẫn cài đặt bằng hình (mỗi trang một bước) đặt cạnh app; cùng nguồn vẽ với ảnh trong app
swiftc -O -o .build/install-guide Tools/InstallGuide.swift
GUIDE="Install Guide.pdf"
.build/install-guide "$OUT/guide-png" "$STAGE/$GUIDE" docs/images/bar-aurora.png docs/brand/AppIcon-1024.png >/dev/null
.build/dmg-layout background "$OUT/bg.png" 1
.build/dmg-layout background "$OUT/bg@2x.png" 2
# Một file TIFF chứa cả bản thường và bản Retina
tiffutil -cathidpicheck "$OUT/bg.png" "$OUT/bg@2x.png" -out "$STAGE/.background/background.tiff" >/dev/null 2>&1

RW="$OUT/rw.dmg"
rm -f "$RW" "$DMG"
# Chừa thêm chỗ trống cho .DS_Store (phần trống nén lại gần như không tốn gì)
SIZE_MB=$(( $(du -sm "$STAGE" | cut -f1) + 20 ))
hdiutil create -quiet -volname "$VOLNAME" -srcfolder "$STAGE" -fs HFS+ -format UDRW -size ${SIZE_MB}m "$RW"
# Gắn tạm (không hiện trong Finder) để ghi bố cục cửa sổ
MNT="$(hdiutil attach "$RW" -nobrowse -noautoopen -readwrite 2>/dev/null | awk -F'\t' '/Apple_HFS/ {print $NF}')"
[[ -d "$MNT" ]] || { echo "Không gắn được $RW"; exit 1; }
trap 'hdiutil detach -quiet "$MNT" 2>/dev/null || true' EXIT
.build/dmg-layout dsstore "$MNT" Barlume.app background.tiff "$GUIDE"
hdiutil detach -quiet "$MNT"
trap - EXIT
hdiutil convert -quiet "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG"
rm -f "$RW"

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
