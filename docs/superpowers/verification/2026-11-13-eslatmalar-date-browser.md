# Eslatmalar date browser verification

Implemented the user-approved native design: today-only `Oldinda` / `Tugagan`, no completion UI, and a selected-day browser with persistent arrows and a tappable date opening a draft calendar. No large browser title or separate filter toolbar.

- Native Qori + widget build: BUILD SUCCEEDED, `/tmp/eslatmalar-date-build.log`.
- Pure model/store checks: PASS. Added selected-day tests for weekday and daily recurrence, historical dates, dates beyond the notification horizon, excluding dates before recurrence starts, explicit dates, today-only filtering, exact due-time partition, descending elapsed order, legacy completion compatibility, moved snoozes, missing prayer data and midnight offsets in both directions.
- Full existing iOS check script: exit 0, `/tmp/eslatmalar-date-checks.log`. Covers menu policy, reminders, advice queues, accounting, widget/prayer caching, bundle resources, notification payloads, cross-process shared state and dashboard provider.
- Three ReminderUITests: 0 failures, `/tmp/eslatmalar-date-ui.xcresult`. Editor/date/time/discard, prayer/weekday creation, and create/browse/cancel/select/edit/relaunch/delete/settings-discard journey.
- Additional browser layout/month-boundary UI test: PASS, `/tmp/eslatmalar-date-layout.xcresult`. Goes across December 31 / January 1 and returns; date heading remains hittable. Final rerun `/tmp/eslatmalar-date-final.xcresult` passes after the prayer edge-case fix and asserts header vertical position is unchanged after calendar dismissal. Full-display screenshots confirm the apparent top-inset shift in `app.screenshot()` was a capture artifact; no speculative layout change was made.
- Saved user JSON compared before/after tests: same two reminders, legacy history and settings (JSON arrays encoding Swift Sets normalized for comparison). Temporary test reminders deleted by the UI tests.
- Scoped independent review found one missing-prayer edge case: adjacent source dates with offsets crossing midnight were not reported as unresolved. A failing regression test reproduced it; the fix checks offset direction and deduplicates unresolved rows. Model checks pass and the reviewer confirmed no remaining actionable findings.
- Screenshots under `output/ui/eslatmalar-date-browser-2026-11-13/`; `reference-*` are approved drawings, the remaining PNGs are simulator output. Final captures use XCUIScreen to include the simulator's full display consistently.

The stored legacy completion/snooze schema and compatibility methods remain to avoid destructive migration. List/detail/notification controls cannot mark completed or snooze; historical completion does not suppress the calendar view. Creation, editing, deletion and notification scheduling remain available.

No unrelated dirty-workspace changes reverted, no commit or deployment. Physical-device notification delivery was not tested.
