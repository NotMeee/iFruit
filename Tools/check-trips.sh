#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
work="$(mktemp -d "$PWD/.build/trips.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
xcrun swiftc -warnings-as-errors Modules/RydeMe/{Trip,Streets,Account}.swift Tools/CheckTrips.swift -o "$work/check"
"$work/check"
