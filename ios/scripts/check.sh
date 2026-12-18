#!/bin/bash
set -euo pipefail

# Run after building the app; simulator must already be booted.
simulator_id="${1:?Usage: bash ios/scripts/check.sh SIMULATOR_UDID APP_BUNDLE}"
app_bundle="${2:?Pass the built Qori.app bundle path}"
repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
check_dir="$(mktemp -d /tmp/yordamchi-mobile-checks.XXXXXX)"
trap 'rm -rf "$check_dir"' EXIT
cd "$repo_root"

swiftc -module-cache-path "$check_dir/cache" ios/Shared/Modules/AppModules.swift ios/Tests/MenuChecks.swift -o "$check_dir/menus"
"$check_dir/menus"
bash ios/scripts/check-reminders.sh
vird_model=ios/Qori/Features/Qori/Models/VirdPlan.swift
reminder_model=ios/Qori/Features/Eslatmalar/Models/Reminder.swift
swiftc -module-cache-path "$check_dir/cache" "$reminder_model" "$vird_model" \
    ios/Tests/VirdPlanChecks.swift -o "$check_dir/vird-plan"
"$check_dir/vird-plan"
swiftc -module-cache-path "$check_dir/cache" "$reminder_model" "$vird_model" \
    ios/Shared/Modules/AppModules.swift ios/Qori/Features/Qori/Services/VirdNotifications.swift \
    ios/Tests/VirdNotificationChecks.swift -o "$check_dir/vird-notifications"
"$check_dir/vird-notifications"
bash ios/scripts/check-widgets.sh
swiftc -module-cache-path "$check_dir/cache" ios/Qori/Features/Nasihat/Models/AdviceQueue.swift ios/Tests/MenuQueueChecks.swift -o "$check_dir/menu-queue"
"$check_dir/menu-queue"
nasihat=ios/Qori/Features/Nasihat
prayer=ios/Shared/Prayer
swiftc -module-cache-path "$check_dir/cache" "$prayer/PrayerSchedule.swift" "$prayer/PrayerScheduleCache.swift" \
    ios/Qori/Features/Eslatmalar/Models/Reminder.swift ios/Qori/Features/Hisob/Models/Ledger.swift \
    ios/Tests/SharedRuleChecks.swift -o "$check_dir/shared-rules"
"$check_dir/shared-rules" shared/tests/mobile-rules.json
swiftc -module-cache-path "$check_dir/cache" "$nasihat/Models/AdviceQueue.swift" \
    ios/Tests/AdviceQueueChecks.swift -o "$check_dir/queue"
"$check_dir/queue"
hisob=ios/Qori/Features/Hisob
swiftc -module-cache-path "$check_dir/cache" "$hisob/Models/Ledger.swift" \
    "$hisob/Models/LedgerReport.swift" "$hisob/Services/LedgerStore.swift" ios/Tests/HisobChecks.swift -o "$check_dir/hisob"
"$check_dir/hisob"
swiftc -module-cache-path "$check_dir/cache" "$prayer/PrayerSchedule.swift" "$prayer/PrayerScheduleCache.swift" \
    "$prayer/PrayerPreferences.swift" "$prayer/PrayerWidgetSnapshot.swift" \
    ios/Qori/Features/Namoz/Services/PrayerAlertPlan.swift ios/Tests/PrayerWidgetChecks.swift -o "$check_dir/widget"
"$check_dir/widget"
swiftc -module-cache-path "$check_dir/cache" "$prayer/PrayerSchedule.swift" "$prayer/PrayerScheduleCache.swift" \
    ios/Tests/PrayerOfflineChecks.swift -o "$check_dir/offline"
"$check_dir/offline"
swiftc -module-cache-path "$check_dir/cache" ios/Qori/Features/Qori/Models/Quran.swift \
    ios/Tests/QuranBundleChecks.swift -o "$check_dir/quran"
"$check_dir/quran" "$app_bundle"
for bundle in "$app_bundle" "$app_bundle/PlugIns/QoriWidget.appex"; do
    plutil -lint "$bundle/PrivacyInfo.xcprivacy"
done

sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
architecture="$(uname -m)"
xcrun --sdk iphonesimulator swiftc -module-cache-path "$check_dir/sim-cache" \
    -target "$architecture-apple-ios16.0-simulator" -sdk "$sdk" \
    ios/Shared/Modules/AppModules.swift ios/Shared/Modules/LedgerRecordingActivity.swift \
    "$hisob/Models/Ledger.swift" "$hisob/Services/LedgerStore.swift" \
    "$hisob/Services/LedgerVoiceRecorder.swift" "$hisob/Services/LedgerVoiceProcessor.swift" \
    ios/Tests/LedgerVoicePrivacyChecks.swift -o "$check_dir/voice-privacy"
xcrun simctl spawn "$simulator_id" "$check_dir/voice-privacy"
qori=ios/Qori/Features/Qori
xcrun --sdk iphonesimulator swiftc -module-cache-path "$check_dir/sim-cache" \
    -target "$architecture-apple-ios16.0-simulator" -sdk "$sdk" \
    "$qori/Models/Quran.swift" "$qori/Services/RecitationPlayer.swift" \
    ios/Tests/RecitationReplayChecks.swift -o "$check_dir/recitation"
xcrun simctl spawn "$simulator_id" "$check_dir/recitation"
for check in Nasihat AdviceNotification; do
    service=NasihatStore
    if [[ "$check" == AdviceNotification ]]; then service=AdviceNotifications; fi
    xcrun --sdk iphonesimulator swiftc -module-cache-path "$check_dir/sim-cache" \
        -target "$architecture-apple-ios16.0-simulator" -sdk "$sdk" \
        "$nasihat/Models/AdviceQueue.swift" "$nasihat/Services/$service.swift" \
        "ios/Tests/${check}Checks.swift" -o "$check_dir/$check"
    if [[ "$check" == Nasihat ]]; then
        xcrun simctl spawn "$simulator_id" "$check_dir/$check" "$app_bundle" "$repo_root/shared/yordamchi_content/books/NasihatBooks" "${3:-}"
    else
        xcrun simctl spawn "$simulator_id" "$check_dir/$check"
    fi
done

eslatmalar=ios/Qori/Features/Eslatmalar
xcrun --sdk iphonesimulator swiftc -module-cache-path "$check_dir/sim-cache" \
    -target "$architecture-apple-ios16.0-simulator" -sdk "$sdk" \
    "$eslatmalar/Models/Reminder.swift" "$eslatmalar/Services/ReminderNotifications.swift" \
    ios/Tests/ReminderNotificationChecks.swift -o "$check_dir/reminder-notifications"
xcrun simctl spawn "$simulator_id" "$check_dir/reminder-notifications"

bash ios/scripts/check-refresh.sh "$simulator_id"

bash ios/scripts/check-shared-prayer-cache.sh "$simulator_id" "$app_bundle"

bash ios/scripts/check-dashboard.sh "$simulator_id"
