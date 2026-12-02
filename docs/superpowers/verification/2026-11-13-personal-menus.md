# Personal menus and unified widget — verification

## Implementation

User-approved settings and widget mockups implemented in native SwiftUI.
All available modules initially enabled; configurable order and launch module; minimum one
module; single-module tab bar removed while Settings remains available.
Menu changes apply only on Save. Private data survives disabling.

Prayer service disables pending/delivered notifications and AlarmKit alarms;
Nasihat cancels scheduling, suspends its queue and resumes future deliveries;
Quran playback/downloads stop when the module view is removed. Disabled deep links
are ignored. Widget shows only enabled modules and previous/next AppIntent buttons
on iOS 17+. Existing widget identifier retained. Actual data summaries are shared
through the App Group; the full ledger and PDF library remain private.

## Checks completed

- App and widget signed simulator builds passed on iPhone 18 Pro, iOS 27.2,
  UDID `D598F8EE-1163-467E-B5E2-D1B2B7DEAE1D`.
- `bash ios/scripts/check.sh … /tmp/namoz-menus-build/Build/Products/Debug-iphonesimulator/Qori.app`
  exited 0. Log `/tmp/namoz-menus-final-checks.log`.
  Includes menu invariants/persistence, queue pause/resume, existing queue/ledger/
  prayer/offline/bundle/Nasihat/notification checks, signed separate-process shared
  cache/preferences/cursor/finance summary reads, and the actual widget provider.
- Menu UI save/cancel/default/single-module test passed in
  `/tmp/namoz-menus-ui-5.xcresult`. It verifies launch default after termination,
  one-tab removal, gear availability, discarded drafts, and gear on all four tabs.
- Real SpringBoard widget UI test passed in `/tmp/namoz-menus-widget-ui.xcresult`:
  buttons cycle through Qori, Nasihat, Hisob, Namoz; disabling three modules leaves
  Hisob and removes navigation buttons. That run's reorder test exposed a clipped
  last row and failed; row insets/height were corrected. The gesture test then
  passed in `/tmp/namoz-menus-reorder-center.xcresult`, verifying saved tab order
  after relaunch. The drag starts inside the native handle, away from its edge.
- Images exported under `output/ui/personal-menus-2026-11-13/`. Images taken during
  WidgetKit transitions may briefly retain the prior visual frame; assertions use
  the updated accessibility tree. The stable single-Hisob image was inspected.
- `git diff --check` and Xcode project `plutil -lint` passed.

## Independent review and regression fixes

One independent read-only review compared against `/tmp/namoz-menus-before/ios`,
not git HEAD (which includes unrelated pre-existing refactors). It found two
material issues, both fixed:

1. A completed widget load could return a captured cursor instead of the current
   page. Provider now resolves current policy and cursor after reading data. The
   provider regression fails with the old selection code (`/tmp/dashboard-provider-red.log`)
   and passes with the fix (`/tmp/dashboard-provider-final.log`).
2. Widget-side networking could continue after Namoz was disabled in the app.
   Widget now reads only the shared cached schedule; app owns all downloads. The
   provider check asserts disabled prayer doesn't even read settings or schedules.

UI testing also found a sheet missing environment objects and native edit mode
blocking primary navigation. Root sheet now shares the environment; reordering
lives in its own list while primary navigation is outside edit mode.

## Decisions and limits

- Kept app minimum iOS 16; widget navigation uses iOS 17+ AppIntents. Older systems
  show the selected primary module without navigation. Not tested on an iOS 16 device.
- Namoz widget now always uses app-downloaded cache, avoiding extension network
  activity. For an uncached region/month the user must open the Namoz page online.
- Widget refresh timing belongs to iOS; reload requests are made after changes,
  but an already-rendered widget image cannot be synchronously removed by the app.
- AlarmKit cancellation and in-flight notification cleanup were reviewed in code;
  physical-device alarm execution/cancellation was not tested. Permission errors
  remain visible through the service's existing issue reporting.
- Tests and screenshots use the existing simulator. Private ledger records were
  not reset. No commits, merges or unrelated working-tree resets were performed.

## Concurrent workspace changes

During final UI verification another change added the Eslatmalar module to the
shared registry, app and widget (10:16). Preserved that implementation. Updated
menu UI scenarios and single-module provider checks to include it. The original
four-module widget test correctly encountered Eslatmalar after Hisob; its old
expectation of returning directly to Namoz was obsolete. A preceding combined
run was interrupted by a simulator test-runner SIGKILL, not an app assertion.

## Final result (five-module integration)

- `/tmp/namoz-menus-five-checks.log`: full mobile script exited 0, including actual
  widget provider and separate-process shared cache/state checks.
- `/tmp/namoz-menus-five-final.xcresult`: drag reorder/save/relaunch test passed.
- `/tmp/namoz-menus-isolated-final.xcresult`: both save/cancel/default/single-module
  and real home-screen widget tests passed, exit 0. Widget cycles through all five
  enabled modules; leaving only Hisob hides every other module and both buttons.
- Earlier SIGKILLs overlapped another chat's Xcode UI runner on the same simulator.
  Final UI run was serialized after that runner finished. Toggle assertions now
  wait for the updated accessibility value instead of sampling during animation.
- Final screenshots replaced earlier captures in `output/ui/personal-menus-2026-11-13/`.
- Final app launched successfully on the simulator, all modules enabled and Namoz
  primary. The additional Eslatmalar implementation is owned by its parallel task.

Widget transition captures are explicitly named `Widget-transition-to-*`: iOS
may still render the previous frame while its accessibility state has advanced.
`Widget-only-Hisob.png` is the inspected stable single-module rendering.
