#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
simulator_id="${1:?Pass simulator ID}"
check_dir="$(mktemp -d /tmp/yordamchi-refresh-checks.XXXXXX)"
trap 'rm -rf "$check_dir"' EXIT
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
prayer=ios/Shared/Prayer
reminders=ios/Qori/Features/Eslatmalar
xcrun --sdk iphonesimulator swiftc -module-cache-path "$check_dir/cache" \
  -target "$(uname -m)-apple-ios16.0-simulator" -sdk "$sdk" \
  "$prayer/PrayerSchedule.swift" "$prayer/PrayerScheduleCache.swift" "$prayer/PrayerPreferences.swift" \
  "$reminders/Models/Reminder.swift" "$reminders/Services/ReminderPrayerTimes.swift" \
  ios/Tests/ReminderPrayerRefreshChecks.swift -o "$check_dir/prayers"
xcrun simctl spawn "$simulator_id" "$check_dir/prayers"
