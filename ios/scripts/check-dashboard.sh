#!/bin/bash
set -euo pipefail
simulator_id="${1:?Pass simulator ID}"
check_dir="$(mktemp -d /tmp/yordamchi-dashboard-checks.XXXXXX)"
trap 'rm -rf "$check_dir"' EXIT
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator swiftc -D HISOB_WIDGET -D DASHBOARD_CHECKS -module-cache-path "$check_dir/cache" \
    -target "$(uname -m)-apple-ios16.0-simulator" -sdk "$sdk" \
    ios/Shared/Modules/*.swift ios/Shared/Prayer/*.swift \
    ios/QoriWidget/NextPrayerWidget.swift ios/Tests/DashboardProviderChecks.swift -o "$check_dir/provider"
xcrun simctl spawn "$simulator_id" "$check_dir/provider"
