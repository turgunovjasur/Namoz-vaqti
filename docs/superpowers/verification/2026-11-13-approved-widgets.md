# Approved widgets — verification

Implemented four independent WidgetKit kinds and eleven home-screen layouts (3 Namoz, 2 Hisob, 3 Eslatmalar, 3 Nasihat). Existing `QoriNextPrayer` widgets retain their identity. No Qori widget or financial values are published.

## Implementation checks

- `bash ios/scripts/check.sh D598F8EE-1163-467E-B5E2-D1B2B7DEAE1D /tmp/yordamchi-approved-widgets/Build/Products/Debug-iphonesimulator/Qori.app` — PASS, exit 0. Includes menus, reminder recurrence/date handling, widget snapshot migration/privacy, unread/due boundaries, ledger, advice notifications/queue, prayer caching, resource integrity, actual signed app/extension cross-process sharing and fixed-module providers.
- Signed simulator `xcodebuild ... -scheme HisobChecks ... build-for-testing` — TEST BUILD SUCCEEDED.
- `bash ios/scripts/render-widgets.sh D598F8EE-1163-467E-B5E2-D1B2B7DEAE1D <output>` — PASS: eleven native layouts plus empty advice and long-text advice states. Inspected prayer, reminder list and long-text rendering.
- `git diff --check` — PASS.

## Problems found and fixed

- A custom `DiscreteFormatStyle` passed in-process tests but WidgetKit's separate renderer rejected its archived timeline (`badTimelineData`), leaving the home widget redacted. Replaced it with the built-in `Date.ComponentsFormatStyle` and `TimeDataSource.dateRange`, rounded up to whole minutes. Home-screen rendering then succeeded. The format is minute-only (`24 min`, including `94 min` for longer intervals), with no second timer or periodic extension wakeups. The locale is set on the text itself because WidgetKit supplies its own environment locale.
- Fresh review found future queued advice could displace read-but-recent advice. The published snapshot now retains the last three delivered items plus unread items. Regression check failed before the fix and passed afterward.
- Gallery tests now scope checks to the widget preview instead of underlying app text, and use the accessible unread-count label.
- One UI run was interrupted by another simultaneous Xcode test on the same simulator (runner killed). It is not treated as a valid product test result.

- A second focused review of the final built-in formatter/provider found no remaining material issues.
- WidgetKit metadata logs contain all three new kinds (`Yordamchi.hisob`, `Yordamchi.eslatmalar`, `Yordamchi.nasihat`) alongside the preserved prayer kind.

## Simulator recovery and UI verification

The infrastructure failure was reproduced and traced before further changes. The failed recovery result (`/tmp/yordamchi-widget-recovery-1.xcresult`) records the dedicated simulator entering **Shutting Down at 17:09:41 while Xcode was installing the test runner**, followed by Mach error `-308` (`server died`). The user confirmed another chat was restarting/cleaning simulators and stopped that work. Earlier simultaneous test jobs also installed the same test runner on the same device. No application-data reset or certificate-trust change was needed.

Recovery uses only `Yordamchi Widget Verification` (`C77B7B0C-3A0E-488A-8DDE-CB30E49B654F`): wait for `simctl bootstatus -b`, disable parallel testing, use one simulator destination, and limit build jobs to two. The device booted in seven seconds and the app launch/screenshot health check succeeded.

The complete rerun **passed all 3 tests, 0 failures, 0 skipped** in `/tmp/yordamchi-widget-recovery-2.xcresult` (17:17 on 2026-11-13):

- `MenuUITests.testWidgetKeepsPrayerAndHidesDisabledModule`: a live minute-only home countdown changes without opening the app; disabled state appears; module is restored.
- `WidgetUITests.testAllApprovedGallerySizes`: all 11 layouts, small prayer without countdown, reminder notes by size, advice count, no Qori widget or large Hisob.
- `WidgetUITests.testWidgetAddEntryColdAndWarmLinks`: fresh launch and already-running app both open the add-entry editor.

A follow-up render-evidence check strengthened changed-countdown assertions and waits two seconds before capturing the next frame. Repeated menu-switch failures remained even when targeting the native UISwitch. Instrumentation showed no Toggle setter invocation for failed taps and approximately 20 prayer-revision changes / notification refreshes per second. This was an app refresh-loop issue in addition to the earlier simulator shutdowns; the initial coordinate hypothesis was insufficient.

### Resumed investigation (20:12 onward, Asia/Tashkent)

- The former temporary result bundles and verification clone were no longer present. Created a new dedicated clone, `3523D6A2-6161-4EB7-AA83-72787D31425C`, from the existing iPhone 18 Pro. Boot completed in 10 seconds; no other Xcode tests were running.
- Root cause: `QoriApp.reminderTaskKey` encoded reminders into a fresh JSON string on every body evaluation. JSON object-key order is not stable: a reproduction using identical reminder inputs produced **8 distinct keys in 100 encodes**, exit 1. Each changed `.task(id:)` key cancelled and restarted prayer refresh, which published another revision and caused another render.
- Replaced serialization with `ReminderRefreshKey: Equatable`, comparing actual inputs (active/enabled state, region, prayer preferences, reminders and browsed day). Removed all temporary `WIDGET_DIAG` instrumentation.
- Regression checks cover unchanged reminders after encode/decode with sets/dictionaries, plus restart-triggering schedule/settings changes. `check-reminders.sh` passes. The signed test build succeeds.
- Runtime log after the fix records four notification-category reads at startup in the sampled 30-second window, rather than the prior continuous ~20-per-second loop.
- Full 15-test UI run completed: 13 passed and two automation gestures failed (a ledger row at the bottom inset and a reorder drag). Bringing the ledger row fully into view and using a deliberate slow drag with a short hold fixed those test interactions. The focused rerun passed both tests. Thus all 15 cases have passing results across the full run and focused rerun; this is not a single clean 15-case run.
- Full `ios/scripts/check.sh` passed again on the dedicated simulator, including signed cross-process App Group/provider probes. Current widget appearance changes were subsequently covered by another passing run of all three widget UI cases.
- The simulator UI is provided by this Xcode's **Device Hub**, not a standalone `Simulator.app`. The dedicated device was selected and shown to the user. CLI/XCTest can run the simulator without opening that viewer.
- Durable evidence is in `output/ui/approved-widgets-2026-11-13/recovery/`: `ui-tests.log`, `ui-summary.json`, `ui-two-recheck.log`, `ui-two-recheck-summary.json`, `checks.log`, `runtime-ui.log`. Historical `/tmp` evidence above belonged to the earlier run and was no longer present on resume.


Reproduce with a signed app, a medium prayer widget on the home screen and cached prayer times, while other chats do not restart the simulator service:

```sh
xcrun simctl bootstatus SIMULATOR_UDID -b
xcodebuild -project ios/Qori.xcodeproj -scheme HisobChecks \
  -destination 'platform=iOS Simulator,id=SIMULATOR_UDID' \
  -jobs 2 -parallel-testing-enabled NO \
  -maximum-concurrent-test-simulator-destinations 1 \
  -only-testing:HisobUITests/WidgetUITests \
  -only-testing:HisobUITests/MenuUITests/testWidgetKeepsPrayerAndHidesDisabledModule \
  CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test
```

## Evidence

- Native PNGs: `output/ui/approved-widgets-2026-11-13/native/`.
- Approved reference board: `output/ui/approved-widgets-2026-11-13/design.png`.
- Build log: `/tmp/yordamchi-approved-build-final.log`.
- Complete checks log: `/tmp/yordamchi-approved-checks-final.log`.

## Scope and limits

Testing uses the installed iOS 27.2 simulator and the iOS 16 deployment target. A physical iPhone build was additionally requested after simulator tests; deployment evidence is recorded below. iOS 18+ uses system-driven minute text; iOS 16–17 has bounded five-minute timeline snapshots. Actual timeline reload timing is controlled by iOS, so no exact ten-second refresh is promised. Native previews are illustrative only when the explicitly labeled sample toggle is on.

Apple reference: [TimeDataSource text rendering](https://developer.apple.com/documentation/swiftui/text/init(_:format:)-8sfgg) and [WidgetKit updates](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date).

## Final runtime and phone verification

The additional foreground/background/resume test passed after correcting the test runner's blocking wait. The final physical-device build and strict signature validation passed; the app was updated in place and launched on the paired iPhone. Both app and widget extension were observed running. See [runtime and energy observations](2026-11-13-runtime-and-energy.md) for measurements, evidence and battery/security limitations.
