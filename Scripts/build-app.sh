#!/bin/zsh
# Builds Nuviko.app with only the Command Line Tools (no Xcode required).
# One app for everyone; Developer Mode opens with an unlock code of the makers
# (Resources/DevKey.pub, made with Scripts/dev-key.swift).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION="0.6.0"
BUILD="20"

NAME="Nuviko"
BUNDLE_ID="io.github.catelixs.nuviko"
ICON="AppIcon"
FLAGS=()
if [ "${1:-}" = "--dev" ]; then
  echo "There is no separate dev build any more: Developer Mode opens with an unlock code." >&2
fi

# For Apple Silicon and Intel when possible, otherwise only for this Mac.
UNIVERSAL=(--arch arm64 --arch x86_64)
if swift build -c release "${FLAGS[@]}" "${UNIVERSAL[@]}"; then
  BINARY="$(swift build -c release "${FLAGS[@]}" "${UNIVERSAL[@]}" --show-bin-path)/Nuviko"
else
  echo "Universal build unavailable; building for this Mac only." >&2
  swift build -c release "${FLAGS[@]}"
  BINARY="$(swift build -c release "${FLAGS[@]}" --show-bin-path)/Nuviko"
fi
echo "Architectures: $(lipo -archs "$BINARY")"

if [ ! -f "Resources/$ICON.icns" ]; then
  rm -rf .build/icon.iconset && mkdir -p .build/icon.iconset Resources
  swift Scripts/build-icon.swift .build/icon.iconset 
  iconutil -c icns .build/icon.iconset -o "Resources/$ICON.icns"
fi

# Put together outside the project: macOS adds file attributes to apps in
# Documents, which makes signing fail.
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/$NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/Nuviko"
strip -S -x "$APP/Contents/MacOS/Nuviko"
cp "Resources/$ICON.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>Nuviko</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>nl</string></array>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>GPL-3.0, github.com/catelixs/Nuviko</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Pictures of the apps that are not installed yet.
ditto Resources/Icons "$APP/Contents/Resources/Icons"
ditto Resources/Previews "$APP/Contents/Resources/Previews"

# Who may unlock Developer Mode: only the public half of the key (Scripts/dev-key.swift).
if [ -f Resources/DevKey.pub ]; then
  cp Resources/DevKey.pub "$APP/Contents/Resources/DevKey.pub"
else
  echo "Note: no Resources/DevKey.pub, so Developer Mode cannot be unlocked. Run: swift Scripts/dev-key.swift" >&2
fi

xattr -cr "$APP"
# With an Apple Developer account: SIGN_IDENTITY="Developer ID Application: …"
if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
  # With the family certificate macOS sees every version as the same app, so it remembers permissions after an update.
  # Without it (on another Mac, or on GitHub) everything still works, ad hoc signed, but macOS asks again after updates.
  OWN="$(security find-identity -p codesigning 2>/dev/null | awk '/"Catelixs Self-Signed"/ { print $2; exit }' || true)"
  if [ -z "$OWN" ]; then echo "Note: no \"Catelixs Self-Signed\" certificate, so ad hoc signed." >&2; fi
  # Hardened runtime: no other program can slip its own code into Nuviko.
  codesign --force --options runtime --sign "${OWN:--}" "$APP"
fi
codesign --verify --strict "$APP"
if grep -rqaF "$HOME" "$APP"; then
  echo "Stopped: the app contains the path of your home folder." >&2
  exit 1
fi
rm -rf "$ROOT/.build/$NAME.app"
ditto "$APP" "$ROOT/.build/$NAME.app"
echo "Built $ROOT/.build/$NAME.app"
