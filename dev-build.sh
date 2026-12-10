#!/bin/bash
# Quick single-architecture build for testing on this Mac: replaces the binary in build/Beans.app.
set -euo pipefail
cd "$(dirname "$0")"
[ -d build/Beans.app ] || ./build.sh
swiftc -target "$(uname -m)-apple-macos11.0" -o build/Beans.app/Contents/MacOS/Beans Sources/*.swift
codesign --force --sign - build/Beans.app
