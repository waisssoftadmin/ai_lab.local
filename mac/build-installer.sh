#!/bin/bash
# Builds "ai_lab.local.app" and the Mac installer ai_lab.local.pkg
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MAC="$ROOT/mac"
BUILD="$ROOT/build"
DIST="$ROOT/dist"
APP="$BUILD/ai_lab.local.app"

rm -rf "$BUILD" "$DIST"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$DIST"

echo "compiling app"
swiftc -O -parse-as-library -framework SwiftUI -framework AppKit \
  -o "$APP/Contents/MacOS/AILabLocal" "$MAC/RunAILocal.swift"

cp "$MAC/Info.plist" "$APP/Contents/Info.plist"
cp "$MAC/waisssoft-logo.png" "$APP/Contents/Resources/waisssoft-logo.png"
cp "$ROOT/install-runai-full.sh" "$APP/Contents/Resources/install-runai-full.sh"
chmod 755 "$APP/Contents/Resources/install-runai-full.sh" "$APP/Contents/MacOS/AILabLocal"

echo "drawing icon"
cp "$MAC/ai-lab-icon.png" "$BUILD/icon-1024.png"
ICONSET="$BUILD/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$BUILD/icon-1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d "$BUILD/icon-1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "signing app"
APP_IDENTITY="Developer ID Application: Aviv Waiss (QQA8B59T79)"
INSTALLER_IDENTITY="Developer ID Installer: Aviv Waiss (QQA8B59T79)"
codesign --force --options runtime --timestamp --sign "$APP_IDENTITY" "$APP/Contents/MacOS/AILabLocal"
codesign --force --options runtime --timestamp --sign "$APP_IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"

echo "building package"
SCRIPTS="$BUILD/pkg-scripts"
PAYLOAD="$BUILD/payload"
mkdir -p "$SCRIPTS" "$PAYLOAD"
cp "$MAC/postinstall" "$SCRIPTS/postinstall"
chmod 755 "$SCRIPTS/postinstall"
cp -R "$APP" "$PAYLOAD/"
pkgbuild --root "$PAYLOAD" \
  --identifier com.local.runai.installer \
  --version 1.0.25 \
  --install-location /Applications \
  --scripts "$SCRIPTS" \
  "$BUILD/RunAILocal-component.pkg"

productbuild --distribution "$MAC/Distribution.xml" \
  --package-path "$BUILD" \
  --resources "$MAC" \
  "$BUILD/RunAILocal.pkg"

PKG="$DIST/ai_lab.local.pkg"
swift - "$BUILD/icon-1024.png" "$BUILD/RunAILocal.pkg" <<'SWIFT'
import AppKit
let args = CommandLine.arguments
guard let image = NSImage(contentsOfFile: args[1]) else {
    fputs("package icon image missing\n", stderr)
    exit(1)
}
if !NSWorkspace.shared.setIcon(image, forFile: args[2], options: []) {
    fputs("could not set the package icon\n", stderr)
    exit(1)
}
SWIFT
productsign --sign "$INSTALLER_IDENTITY" --timestamp "$BUILD/RunAILocal.pkg" "$PKG"

echo "built $PKG"
