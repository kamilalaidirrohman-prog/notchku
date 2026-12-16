#!/bin/bash
# Build NotchKu:            ./build.sh
# Build + install & buka:   ./build.sh install   (ke ~/Applications, dipakai Buka saat login)
# Bikin installer rilis:    ./build.sh dmg       (Intel + Apple Silicon, butuh Xcode) → dist/
# Tes otomatis:             swift test
set -euo pipefail
cd "$(dirname "$0")"

MODE="${1:-}"
if [ "$MODE" = "dmg" ]; then
  FLAGS=(-c release --arch arm64 --arch x86_64)
else
  FLAGS=(-c release)
fi
swift build "${FLAGS[@]}"
BIN="$(swift build "${FLAGS[@]}" --show-bin-path)/NotchKu"

# App dirakit di dalam .build (folder hasil build), jadi folder proyek tetap bersih.
APP=.build/NotchKu.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
# Buang simbol debug: app lebih kecil & lebih cepat dimuat.
strip -x "$APP/Contents/MacOS/NotchKu"
cp Info.plist "$APP/Contents/"
cp Resources/NotchKu.icns "$APP/Contents/Resources/"
# Hardened runtime: blokir suntik kode/dylib asing ke app. Izin kalender dideklarasikan eksplisit.
# Pakai sertifikat lokal "NotchKu Local Signing" (di Keychain) kalau ada: identitas app jadi tetap,
# jadi izin Aksesibilitas/Kalender nggak ilang tiap update. Nggak ada → tanda tangan ad-hoc.
IDENTITY="NotchKu Local Signing"
security find-certificate -c "$IDENTITY" >/dev/null 2>&1 || IDENTITY="-"
codesign --force --options runtime --entitlements NotchKu.entitlements --sign "$IDENTITY" "$APP"
echo "Selesai: $APP"

if [ "$MODE" = "install" ]; then
  DEST="$HOME/Applications/NotchKu.app"
  pkill -x NotchKu 2>/dev/null || true
  sleep 0.5
  mkdir -p "$HOME/Applications"
  rm -rf "$DEST"
  cp -R "$APP" "$DEST"
  open "$DEST"
  echo "Terpasang & dibuka: $DEST"
elif [ "$MODE" = "dmg" ]; then
  VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
  DMG="dist/NotchKu-$VERSION.dmg"
  STAGE=$(mktemp -d)
  trap 'rm -rf "$STAGE"' EXIT
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications" # tinggal seret ke sini
  mkdir -p dist
  rm -f "$DMG"
  hdiutil create -quiet -volname "NotchKu" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"
  echo "Installer: $DMG"
  shasum -a 256 "$DMG"
fi
