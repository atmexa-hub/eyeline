#!/bin/bash
# Build a universal Release Eyeline.app and package dist/Eyeline.dmg.
# Run on a Mac with Xcode 16 or newer (macOS 15 SDK). No Xcode GUI required.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v swift >/dev/null 2>&1 || ! command -v xcrun >/dev/null 2>&1; then
  echo "Eyeline needs Xcode 16 or newer on macOS." >&2
  exit 1
fi

SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version)"
SDK_MAJOR="${SDK_VERSION%%.*}"
if [[ "$SDK_MAJOR" -lt 15 ]]; then
  echo "The macOS 15 SDK or newer is required (found $SDK_VERSION)." >&2
  exit 1
fi

SWIFT_FLAGS=()
if [[ "$SDK_MAJOR" -ge 26 ]]; then
  SWIFT_FLAGS+=(-Xswiftc -DEYELINE_LIQUID_GLASS)
  echo "macOS $SDK_VERSION SDK: enabling native Liquid Glass."
else
  echo "macOS $SDK_VERSION SDK: building the material fallback. Re-run with the macOS 26 SDK for system Liquid Glass."
fi

export MACOSX_DEPLOYMENT_TARGET=15.0

build_arch() {
  local arch="$1"
  local triple="${arch}-apple-macosx15.0"
  local scratch="$ROOT/.build/${arch}"
  echo "Compiling $triple" >&2
  # Keep swift's log off stdout so the function can return the binary path.
  if [[ ${#SWIFT_FLAGS[@]} -gt 0 ]]; then
    swift build -c release --triple "$triple" --scratch-path "$scratch" --product Eyeline "${SWIFT_FLAGS[@]}" >&2
  else
    swift build -c release --triple "$triple" --scratch-path "$scratch" --product Eyeline >&2
  fi
  local bin
  bin="$(find "$scratch" -type f -name Eyeline ! -path '*.dSYM/*' -print -quit)"
  if [[ -z "$bin" ]]; then
    echo "Could not find the $arch Eyeline binary." >&2
    exit 1
  fi
  printf '%s\n' "$bin"
}

ARM="$(build_arch arm64)"
INTEL="$(build_arch x86_64)"

mkdir -p "$ROOT/dist"
UNIVERSAL="$ROOT/dist/Eyeline"
lipo -create "$ARM" "$INTEL" -output "$UNIVERSAL"
lipo -info "$UNIVERSAL"

if [[ ! -f "$ROOT/Resources/AppIcon-1024.png" ]]; then
  python3 "$ROOT/scripts/generate-icon.py"
fi

ICONSET="$ROOT/dist/Eyeline.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
# iconutil names: pixel size follows the @2x suffix.
sips -z 16 16     "$ROOT/Resources/AppIcon-1024.png" --out "$ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32     "$ROOT/Resources/AppIcon-1024.png" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$ROOT/Resources/AppIcon-1024.png" --out "$ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64     "$ROOT/Resources/AppIcon-1024.png" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$ROOT/Resources/AppIcon-1024.png" --out "$ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256   "$ROOT/Resources/AppIcon-1024.png" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$ROOT/Resources/AppIcon-1024.png" --out "$ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512   "$ROOT/Resources/AppIcon-1024.png" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$ROOT/Resources/AppIcon-1024.png" --out "$ICONSET/icon_512x512.png" >/dev/null
sips -z 1024 1024 "$ROOT/Resources/AppIcon-1024.png" --out "$ICONSET/icon_512x512@2x.png" >/dev/null
iconutil -c icns "$ICONSET" -o "$ROOT/dist/AppIcon.icns"

APP="$ROOT/dist/Eyeline.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$UNIVERSAL" "$APP/Contents/MacOS/Eyeline"
chmod +x "$APP/Contents/MacOS/Eyeline"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/dist/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$ROOT/Resources/Eyeline.entitlements" "$APP/Contents/Resources/Eyeline.entitlements"

# Ad-hoc signature so Apple Silicon will launch the unsigned build.
# Gatekeeper still requires right-click > Open until it is Developer ID signed and notarized.
codesign --force --sign - --entitlements "$ROOT/Resources/Eyeline.entitlements" "$APP"
codesign --verify --verbose=2 "$APP"

STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/Eyeline.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create \
  -volname "Eyeline" \
  -srcfolder "$STAGE" \
  -ov \
  -format UDZO \
  "$ROOT/dist/Eyeline.dmg"
rm -rf "$STAGE"

echo "Built $ROOT/dist/Eyeline.dmg"
