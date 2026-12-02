# Reminder display refresh optimization

Replaced the reminder list's one-second `TimelineView` with a cancellable display clock. It waits until the next wall-clock minute, an earlier reminder due time, or the nearest reminder's countdown boundary. Normal minute-aligned schedules therefore request 60 clock updates per hour instead of 3,600. Store/prayer-data changes still refresh immediately and can cause additional updates; this is not a claim of exactly 60 total SwiftUI body evaluations or a measured 60-fold battery improvement.

`ReminderListRefreshKey` compares semantic inputs (visibility/active scene, browsed date, reminder definitions and prayer revision). Updating the display's `now` does not change this key. Leaving the screen or entering the background cancels the sleeping task; returning refreshes the current date immediately. Each wake recalculates the day, so midnight changes the list. Legacy snoozes with seconds preserve their exact boundary rather than waiting for the following whole minute.

## Verification

- RED: the new model check failed against the previous one-second cadence: `An unchanged minute must not cause per-second redraws`, exit 133. Evidence: `output/ui/eslatmalar-refresh-2026-11-13/checks-red.log`.
- GREEN: boundary checks pass for unchanged minutes, exact due transition, strictly advancing boundaries, midnight, second-bearing legacy snoozes/countdowns, date-browser behavior and 60 scheduled clock updates in an ordinary hour. Evidence: `checks-green.log`.
- Full `ios/scripts/check.sh` passes: model/store, notification, cache, resource, signed cross-process App Group and widget-provider checks. Evidence: `all-checks.log`.
- iPhone Debug build and strict deep signature verification pass. Evidence: `iphone-build.log`, `iphone-signature.log`.

- All **7 ReminderUITests passed, 0 failures and 0 skipped**, in 455.120 seconds on the dedicated iOS 27.2 simulator. The new live test verified immediate display after saving, exact movement across the current-time divider, and correct clock time after 65 seconds in background. Existing creation/edit/deletion, date selection/discard, month navigation, prayer-linked and weekday flows also passed. Evidence: `ui-tests.log`, `ui-summary.json`; result bundle: `/tmp/yordamchi-reminder-refresh.xcresult`.
- The tested app was updated in place on the paired iPhone 17 Pro Max and launched successfully. No uninstall or data reset was performed. Evidence: `iphone-install.json`, `iphone-launch.json`.
- `git diff --check` passed. Existing SDK/XCTest compatibility and AppIntents metadata warnings remain in the build log; no app compile errors or test failures occurred.

## Limits

This change reduces scheduled display work. It does not establish a particular physical battery saving, battery health result or temperature reduction. Existing foreground data refreshes and notifications retain their behavior. The audit report from the preceding task is sealed and describes the earlier source snapshot; this verification records the later optimization separately.
