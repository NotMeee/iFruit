#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
test -d Vendor/MapLibre.xcframework || { echo 'Run Tools/bootstrap.sh first.' >&2; exit 1; }
mkdir -p .build
stage="$(mktemp -d "$root/.build/pack.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
xcodebuild -quiet -project iFruit.xcodeproj -scheme iFruit -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$root/.build/Device" \
  ARCHS=arm64 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' \
  AD_HOC_CODE_SIGNING_ALLOWED=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES build
app="$stage/Payload/iFruit.app"
mkdir -p "$stage/Payload"
ditto --norsrc --noextattr --noacl .build/Device/Build/Products/Release-iphoneos/iFruit.app "$app"
map="$app/Frameworks/MapLibre.framework"
for binary in "$app/iFruit" "$map/MapLibre"; do
    test "$(xcrun lipo -archs "$binary")" = arm64
    xcrun vtool -show-build "$binary" | awk '/platform IOS$/ {ios=1} END {exit !ios}'
    if codesign -d "$binary" 2>/dev/null; then codesign --remove-signature "$binary"; fi
    if codesign -d "$binary" 2>/dev/null; then exit 1; fi
done
otool -L "$app/iFruit" | awk '/@rpath\/MapLibre.framework\/MapLibre / {ok=1} END {exit !ok}'
test ! -e "$map/_CodeSignature"
test ! -e "$app/_CodeSignature"
test ! -e "$app/embedded.mobileprovision"
python3 Tools/verify.py "$stage"
# Re-sign a throwaway extraction, never the distributed unsigned archive.
ditto -x -k "$stage/iFruit.ipa" "$stage/trial"
trial="$stage/trial/Payload/iFruit.app"
xcrun swift Tools/VerifyMedia.swift "$trial"
codesign --force --sign - --timestamp=none "$trial/Frameworks/MapLibre.framework"
codesign --force --sign - --timestamp=none "$trial"
codesign --verify --deep --strict --verbose=2 "$trial"
mv "$stage/iFruit.ipa" "$root/.build/iFruit.ipa"
shasum -a 256 "$root/.build/iFruit.ipa"
