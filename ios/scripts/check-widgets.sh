#!/bin/bash
set -euo pipefail
check_dir="$(mktemp -d /tmp/yordamchi-widgets.XXXXXX)"
trap 'rm -rf "$check_dir"' EXIT
swiftc -module-cache-path "$check_dir/cache" ios/Shared/Modules/AppModules.swift \
  ios/Qori/Features/Eslatmalar/Models/Reminder.swift ios/Tests/WidgetChecks.swift -o "$check_dir/check"
"$check_dir/check"
