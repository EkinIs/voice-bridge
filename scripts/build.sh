#!/bin/bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
BUILD="$ROOT/build"
APP="$BUILD/Voice Bridge.app"
[[ $(uname -m) == arm64 ]] || { echo 'Apple Silicon gerekli.' >&2; exit 1; }
mkdir -p "$BUILD" "$APP/Contents/MacOS" "$APP/Contents/Resources"
# C engine: sources only, native arm64, no upstream install scripts.
clang -std=gnu99 -Os -Wno-address-of-packed-member -target arm64-apple-macos13 \
 -I"$ROOT/tpws-source/epoll-shim/include" -I"$ROOT/tpws-source/macos" \
 "$ROOT"/tpws-source/*.c "$ROOT"/tpws-source/epoll-shim/src/*.c \
 -lz -lpthread -Wl,-dead_strip -o "$BUILD/tpws"
# Callers may point Go caches inside their workspace; no package installer runs.
MACOSX_DEPLOYMENT_TARGET=13.0 CGO_CFLAGS="-mmacosx-version-min=13.0" CGO_LDFLAGS="-mmacosx-version-min=13.0" GOOS=darwin GOARCH=arm64 CGO_ENABLED=1 go -C "$ROOT/source" build -mod=vendor -buildvcs=false -trimpath -o "$BUILD/voicebridge-relay" ./cmd/voicebridge-relay
swiftc -parse-as-library -O -target arm64-apple-macos13 \
 -framework SwiftUI -framework AppKit "$ROOT"/Sources/*.swift -o "$APP/Contents/MacOS/VoiceBridge"
swift "$ROOT/scripts/MakeIcon.swift" "$BUILD"
cp "$BUILD/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
rm -f "$BUILD/AppIcon.icns"
for lang in tr en ru zh-Hans; do
 mkdir -p "$APP/Contents/Resources/$lang.lproj"
 cp "$ROOT/Resources/$lang.lproj/InfoPlist.strings" "$APP/Contents/Resources/$lang.lproj/"
done
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>tr.voicebridge.relay.ui</string>
<key>CFBundleDisplayName</key><string>Voice Bridge</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleName</key><string>Voice Bridge</string>
<key>CFBundleExecutable</key><string>VoiceBridge</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.8.0</string>
<key>CFBundleVersion</key><string>13</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>Kurulum sırasında PS5’i bulmak için yerel ağınıza bir PlayStation keşif mesajı gönderilir.</string>
<key>NSAppleEventsUsageDescription</key><string>Geçit servisini yönetici izniyle başlatmak ve durdurmak için.</string>
</dict></plist>
PLIST
for executable in "$BUILD/tpws" "$BUILD/voicebridge-relay"; do codesign --force --sign - "$executable"; done
codesign --force --options runtime --sign - "$APP"
for executable in "$BUILD/tpws" "$BUILD/voicebridge-relay" "$APP/Contents/MacOS/VoiceBridge"; do
 [[ $(lipo -archs "$executable") == arm64 ]] || exit 1
 codesign --verify --strict "$executable"
done
printf 'Native ARM64 çıktı: %s\n' "$APP"

(cd "$BUILD" && shasum -a 256 tpws voicebridge-relay "Voice Bridge.app/Contents/MacOS/VoiceBridge" "Voice Bridge.app/Contents/Info.plist" > SHA256SUMS)
