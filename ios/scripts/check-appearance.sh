#!/bin/bash
set -euo pipefail
simulator_id="${1:?Pass a booted simulator ID}"
check_dir="$(mktemp -d /tmp/yordamchi-appearance.XXXXXX)"
trap 'rm -rf "$check_dir"' EXIT
cd "$(dirname "$0")/../.."
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator swiftc -module-cache-path "$check_dir/cache" \
  -target "$(uname -m)-apple-ios16.0-simulator" -sdk "$sdk" \
  ios/Qori/DesignSystem/Palette.swift ios/Tests/AppearanceChecks.swift -o "$check_dir/check"
xcrun simctl spawn "$simulator_id" "$check_dir/check"
