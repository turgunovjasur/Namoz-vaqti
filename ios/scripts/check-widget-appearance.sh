#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
check_dir="$(mktemp -d /tmp/yordamchi-widget-appearance.XXXXXX)"
trap 'rm -rf "$check_dir"' EXIT
swiftc -module-cache-path "$check_dir/cache" ios/Shared/Modules/AppModules.swift \
  ios/Tests/WidgetAppearanceChecks.swift -o "$check_dir/check"
"$check_dir/check"
