#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build docs/assets
swiftc -parse-as-library -D WINDOW_SNAPSHOTS -target arm64-apple-macos13 Sources/*.swift tests/WindowSnapshots.swift -o build/snapshots
build/snapshots
