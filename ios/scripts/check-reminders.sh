#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
checks_dir="$(mktemp -d /tmp/eslatmalar-checks.XXXXXX)"
trap 'rm -rf "$checks_dir"' EXIT
swiftc -module-cache-path "$checks_dir/cache" \
  ios/Qori/Features/Eslatmalar/Models/Reminder.swift \
  ios/Qori/Features/Eslatmalar/Services/ReminderStore.swift \
  ios/Tests/ReminderChecks.swift -o "$checks_dir/reminders"
"$checks_dir/reminders"
