#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -parse-as-library src/macos/UpdateKey.swift src/macos/UpdateInstaller.swift src/macos/UpdateChecker.swift tests/Updates.swift -o "$work/test-updates"
"$work/test-updates" "$@"
