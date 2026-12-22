#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
test -d Vendor/MapLibre.xcframework || { echo 'Run Tools/bootstrap.sh first.' >&2; exit 1; }
if [[ $# -lt 3 ]]; then
  echo 'Usage: Tools/test.sh SIMULATOR_UDID RUN_NAME DERIVED_DATA_NAME [testMethod ...]' >&2
  exit 2
fi
device="$1"; label="$2"; folder="$3"; shift 3
for name in "$label" "$folder"; do
  [[ $name =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]] || { echo 'Use a simple run and build name.' >&2; exit 2; }
done
mkdir -p .build
# The two captures are independent runs that start with fresh notifications.
filters=('-only-testing:iFruitUITests/HandsetTests'
         '-skip-testing:iFruitUITests/HandsetTests/testZVisualTour'
         '-skip-testing:iFruitUITests/HandsetTests/testZWalkthrough')
if [[ $# -gt 0 ]]; then
  filters=()
  for method in "$@"; do filters+=("-only-testing:iFruitUITests/HandsetTests/$method"); done
fi
result=".build/$label.xcresult"
test ! -e "$result" || { echo 'Choose a new run name. Previous results are kept in .build.' >&2; exit 2; }
status=0
xcodebuild -project iFruit.xcodeproj -scheme iFruit -configuration Debug -sdk iphonesimulator \
  -destination "id=$device,arch=arm64" -derivedDataPath ".build/$folder" -parallel-testing-enabled NO \
  -resultBundlePath "$result" "${filters[@]}" SWIFT_TREAT_WARNINGS_AS_ERRORS=YES test > ".build/$label.log" 2>&1 || status=$?
if [[ -d "$result" ]]; then
  xcrun xcresulttool get test-results summary --path "$result" > ".build/$label-summary.json"
  python3 - ".build/$label-summary.json" <<'PY'
import json, sys
result=json.load(open(sys.argv[1]))
print(result.get('result'),result.get('passedTests'),'passed',result.get('failedTests'),'failed')
for item in result.get('testFailures',[]): print(item['testName'],item['failureText'][:320])
PY
  xcrun xcresulttool export attachments --path "$result" --output-path ".build/$label-shots" > ".build/$label-files.log"
fi
exit "$status"
