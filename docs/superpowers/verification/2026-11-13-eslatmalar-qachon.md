# Unified Qachon verification

## Follow-up: two-line selection summaries

Qachon now shows a short heading with actual selected dates/weekdays below it. Examples: `3 ta sana` / `3, 4, 12-noyabr`, `Haftada 3 kun` / `Du, Se, Ju kunlari`. Dates are sorted and grouped by month; different years are explicit. A single weekday uses its full name, seven weekdays use Har kuni. Legacy weekly schedules display their original weekday. Secondary text uses one line and tail truncation; opening the row retains the full selection.

- Model regression initially failed on the old weekday heading (`/tmp/eslatmalar-summary-red.log`), then passed. Added literal expectations for date ordering/grouping, month/year boundaries, selected weekdays, one/seven weekdays and legacy weekly schedules.
- Full iOS checks passed, exit 0: `/tmp/eslatmalar-summary-checks.log`.
- Initial screenshot inspection caught an oversized row and a disappearing field label. Replaced the adaptive Label in this row with an explicit fixed-size icon/title group and a flexible trailing summary. Final UI checks assert the field name stays hittable and the row remains below 90 points at default text size.
- Two intermediate combined UI runs failed while selecting switches in the partially presented weekday sheet (`/tmp/eslatmalar-summary-layout.xcresult`, `/tmp/eslatmalar-summary-verified.xcresult`). The weekday UI test is now isolated, expands the sheet and waits for each switch state. Final date/time/cancel and weekday-summary tests both pass: `/tmp/eslatmalar-summary-isolated.xcresult`, 2 tests, 0 failures.
- Final screenshots inspected and saved under `output/ui/eslatmalar-qachon-2026-11-13/two-line-summary/`. They cover multiple dates, three weekdays and the long seven-day summary.
- Native build passes. Xcode reports test-runner deployment-target warnings for XCTest libraries built for iOS 17 and an unused AppIntents metadata warning; no compile errors.
- Persisted state equals the original backup after normalizing Set order: two reminders, history and settings unchanged. No schema or scheduling changes. Updated app remains installed on the simulator.

## Follow-up: four choices and a shared calendar

The later user request supersedes the six-option design below: removed the Har hafta and Bir nechta sana menu entries. Qachon now offers Bugun, Boshqa sana, Har kuni and Hafta kunlari. Boshqa sana supports one or multiple selected dates and applies them only with Tanlash. Empty selection disables confirmation; one date is saved as a one-time reminder, multiple dates retain explicit-date scheduling. Existing weekly reminders remain supported and open Hafta kunlari with their original weekday and start anchor. Back restores the prior draft.

- UI regression first failed because the old calendar dismissed on tapping a day: `/tmp/eslatmalar-four-options-red.xcresult`.
- Updated editor/calendar/time/cancel and prayer/weekday/save/delete journeys: 2 tests passed, zero failures in `/tmp/eslatmalar-four-options-final.xcresult`; native build passed without warnings.
- Complete iOS check script passed, exit 0: `/tmp/eslatmalar-four-options-checks.log`.
- Inspected final menu and multi-selection calendar screenshots in `output/ui/eslatmalar-qachon-2026-11-13/four-options/`.
- Compared persisted state after tests: original two reminders, history and settings unchanged. Updated app installed on the same simulator; no schema changes.

## Initial implementation

Implemented the approved reminder editor: one Qachon row replaces Sana and Takrorlash. New reminders default to Bugun / Bir marta, including near midnight in Asia/Tashkent. The row opens Bugun, Boshqa sana, Har kuni, Har hafta, Hafta kunlari and Bir nechta sana. Vaqt remains separate. Existing schedules retain their anchors unless a new rule is explicitly selected.

- Pure reminder checks pass via `bash ios/scripts/check-reminders.sh`: today default near midnight, recurrence anchors, all selection summaries, transitions, and existing schedule/store regressions.
- Native app/widget and UI runner compile successfully with Xcode. All four reminder UI journeys passed, zero failures: `/tmp/eslatmalar-qachon-ui.xcresult`. Covers dates, time, multiple dates, prayer-linked timing, weekdays, save/edit/relaunch/delete, date browsing and settings cancellation.
- Full iOS check script passed: `/tmp/eslatmalar-qachon-checks.log`. Includes reminder notifications, menu/accounting/advice regressions, prayer caches, bundled resources and app/widget shared state.
- Independent scoped review identified that Back from a detail selector retained an unconfirmed draft. A UI regression reproduced it in `/tmp/eslatmalar-qachon-back-red.xcresult`. Each subpage now snapshots before mutation and restores on Back. The final editor UI test passed in `/tmp/eslatmalar-qachon-final.xcresult`, verifying the original Bugun selection and both selected dates survive unconfirmed weekday/date edits. Follow-up review found no remaining actionable issues.
- Real full-display simulator captures inspected and saved in `output/ui/eslatmalar-qachon-2026-11-13/`. The option capture waits until the last option is hittable so it records the completed sheet animation; all six options fit. `reference.png` is the approved mockup; other images are simulator captures.
- Original persisted state compared with `/tmp/eslatmalar-qachon-user-before.json`: the same two reminders, one legacy history entry and settings, normalizing Swift Set array order. Test reminders were deleted by the test journeys. No schema migration.
- Final app remains installed on iPhone 18 Pro simulator `D598F8EE-1163-467E-B5E2-D1B2B7DEAE1D`. `git diff --check` passes. No commit or unrelated workspace changes reverted.
