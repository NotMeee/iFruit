#!/bin/bash
# Restore the two upstream binary slices without installing a package manager.
set -euo pipefail
cd "$(dirname "$0")/.."
url='https://github.com/maplibre/maplibre-native/releases/download/ios-v6.25.0/MapLibre.dynamic.xcframework.zip'
expected='d758f92d7a9001080b9a596960684cb60b84e0fb2b6cde6f8c5cdb59ca87c1ad'
mkdir -p .build Vendor
temp="$(mktemp -d "$PWD/.build/maplibre.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
archive="$temp/maplibre.zip"
if [[ $# -gt 1 ]]; then
    echo 'Usage: Tools/bootstrap.sh [path-to-MapLibre.dynamic.xcframework.zip]' >&2
    exit 2
elif [[ $# == 1 ]]; then
    cp "$1" "$archive"
else
    python3 - "$url" "$archive" <<'PY'
import shutil, sys, urllib.error, urllib.request

class HTTPSRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not newurl.lower().startswith('https://'):
            raise SystemExit('Insecure redirect blocked')
        return super().redirect_request(req, fp, code, msg, headers, newurl)

opener = urllib.request.build_opener(HTTPSRedirect())
print('Fetching MapLibre Native from GitHub…', flush=True)
for attempt in range(3):
    try:
        with opener.open(sys.argv[1], timeout=45) as response, open(sys.argv[2], 'wb') as output:
            shutil.copyfileobj(response, output)
        break
    except OSError as error:
        if attempt == 2:
            raise SystemExit('Download failed. Pass a local copy of the official ZIP to Tools/bootstrap.sh.') from error
        print('Download interrupted. Retrying…', flush=True)
PY
fi
printf '%s  %s\n' "$expected" "$archive" | shasum -a 256 -c -
ditto -x -k "$archive" "$temp/extracted"
name=MapLibre.xcframework
src="$temp/extracted/$name"
for slice in ios-arm64 ios-arm64_x86_64-simulator; do
    test -s "$src/$slice/MapLibre.framework/MapLibre"
done
if [[ -e "Vendor/$name" ]]; then
    if ! diff -qr "$src" "Vendor/$name" >/dev/null; then
        echo 'An existing MapLibre differs. Move it aside and run this command again.' >&2
        exit 1
    fi
else
    mv "$src" "Vendor/$name"
fi
echo 'MapLibre Native 6.25.0 verified. Open iFruit.xcodeproj.'
