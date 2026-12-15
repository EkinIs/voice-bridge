#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
for name in PresenceState ConsoleAddress RelayPhase Language; do
 swiftc "Sources/$name.swift" "tests/${name}Tests.swift" -o "build/test$name"
 "build/test$name"
done
swiftc Sources/{SonyPrefixes,ConsoleDiscovery,ConsoleAddress}.swift tests/DiscoveryTests.swift -o build/testDiscovery
build/testDiscovery
python3 -B -m unittest discover -s tests
go -C source test -mod=vendor -race -count=1 ./...
for script in scripts/*.sh; do bash -n "$script"; done
