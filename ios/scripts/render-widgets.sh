#!/bin/bash
set -euo pipefail
simulator_id="${1:?Pass simulator ID}"
output_dir="${2:?Pass absolute output directory}"
check_dir="$(mktemp -d /tmp/yordamchi-widget-render.XXXXXX)"
trap 'rm -rf "$check_dir"' EXIT
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator swiftc -D HISOB_WIDGET -module-cache-path "$check_dir/cache" \
  -target "$(uname -m)-apple-ios16.0-simulator" -sdk "$sdk" \
  ios/Shared/Modules/*.swift ios/Shared/Prayer/*.swift ios/Tests/WidgetRenderChecks.swift -o "$check_dir/render"
xcrun simctl spawn "$simulator_id" "$check_dir/render" "$output_dir"
