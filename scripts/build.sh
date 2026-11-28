#!/bin/bash
# Build Poni.app. Pakai --install untuk memasang ke /Applications dan menjalankannya.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
BUILD="$ROOT/build"
ADAPTER="$ROOT/Vendor/mediaremote-adapter"
FW="$BUILD/MediaRemoteAdapter.framework"
mkdir -p "$BUILD"

# 1. MediaRemoteAdapter.framework (dibangun sekali; hapus build/ untuk membangun ulang)
if [ ! -f "$FW/Versions/A/MediaRemoteAdapter" ]; then
  echo "→ Membangun MediaRemoteAdapter.framework"
  rm -rf "$FW"
  mkdir -p "$FW/Versions/A/Resources"
  clang -dynamiclib -fobjc-arc -fvisibility=default -arch arm64 -mmacosx-version-min=14.0 -O2 \
    -I"$ADAPTER/include" -I"$ADAPTER/src" \
    "$ADAPTER"/src/adapter/*.m "$ADAPTER"/src/private/*.m "$ADAPTER"/src/utility/*.m \
    -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
    -install_name "@rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter" \
    -o "$FW/Versions/A/MediaRemoteAdapter"
  cat > "$FW/Versions/A/Resources/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MediaRemoteAdapter</string>
<key>CFBundleIdentifier</key><string>com.vandenbe.MediaRemoteAdapter</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>0.1.0</string>
</dict></plist>
PLIST
  ln -s A "$FW/Versions/Current"
  ln -s Versions/Current/MediaRemoteAdapter "$FW/MediaRemoteAdapter"
  ln -s Versions/Current/Resources "$FW/Resources"
fi

# 2. Swift
echo "→ Membangun Poni"
swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/Poni"

# 3. Rakit bundle .app
APP="$BUILD/Poni.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Poni"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R "$FW" "$APP/Contents/Resources/"
cp "$ADAPTER/bin/mediaremote-adapter.pl" "$APP/Contents/Resources/"
cp Resources/poni-hook.sh "$APP/Contents/Resources/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
codesign --force --sign - "$APP/Contents/Resources/MediaRemoteAdapter.framework"
codesign --force --sign - "$APP"
echo "✓ $APP"

# 4. Pasang
if [ "${1:-}" = "--install" ]; then
  pkill -x Poni 2>/dev/null || true
  sleep 0.5
  rm -rf /Applications/Poni.app
  cp -R "$APP" /Applications/
  open /Applications/Poni.app
  echo "✓ Terpasang di /Applications/Poni.app"
fi
