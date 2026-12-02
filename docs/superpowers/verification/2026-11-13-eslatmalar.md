# Eslatmalar verification — 2026-11-13

## Implemented
Approved first list design in native SwiftUI. Fifth configurable menu, deep link,
editor with fixed/prayer-relative times, recurrence/custom weekdays, per-occurrence
completion history, snooze, edit/delete, settings and protected atomic local storage.
Eight feature source files under `ios/Qori/Features/Eslatmalar`.

## Evidence
- `bash ios/scripts/check-reminders.sh` — PASS: fixed/recurring schedules,
  future start dates, short-month and previous-month coverage, prayer offsets and
  missing schedules, notification capacity, completion idempotence, snooze,
  relaunch persistence, validation, failed-write and corrupt-file protection.
- `ReminderNotificationChecks` compiled for and executed on iPhone simulator —
  PASS: notification ID, route payload, content, timezone, sound and replacement.
- `bash ios/scripts/check.sh <simulator> <Qori.app>` — PASS: menu, Nasihat queue,
  Hisob, offline prayer/cache, bundle resources, notification content, actual shared
  app/widget cache and widget provider checks.
- Qori and its widget built successfully in native Xcode test builds.
- `ReminderUITests.testReminderJourney` — PASS on latest app code: create,
  repeat, snooze, relaunch, edit, complete, history, delete and settings.
- `ReminderUITests.testPrayerAndCustomWeekdayScreens` — PASS: prayer-relative
  editor, custom weekday choice, save, reopen and confirmed deletion via editor.
- `git diff --check` — clean.

Simulator: iPhone 18 Pro, iOS 27.2, UDID D598F8EE-1163-467E-B5E2-D1B2B7DEAE1D.
Native captures and ImageGen design boards: `output/ui/eslatmalar-2026-11-13/`.

## Review and fixes
Independent read-only reviewer found four issues, all addressed:
1. Calendar month sampling skipped February — derive unique months from actual
   occurrence candidates, including yesterday for positive midnight offsets.
2. Notification capacity assumed prayer pruning — count actual pending requests,
   trim older prayer allocations before network loading, and cap retained+new
   requests even with incomplete offline reconciliation.
3. Date edits retained stale detail occurrence — close detail after successful
   edit, requiring a fresh occurrence to be opened.
4. Unresolved prayer reminders had no delete path — confirmed delete in editor.

## Implementation decisions and limits
- Work remained in the existing dirty checkout so in-progress mobile restructuring
  was preserved. No commit or deployment, and no unrelated changes were reverted.
- Local notifications use a rolling queue of up to 20 personal requests. App
  foreground and changes refill it; settings expose count and last scheduled date.
  While the module is enabled, prayer notifications reserve at most 40 requests;
  alarm scheduling remains unchanged. No indefinite background execution promise.
- Prayer reminders require cached or downloaded region/month tables. Missing
  schedules are visible, editable and deletable; no guessed times.
- Native system controls intentionally follow the installed iOS appearance.
- Physical-device alert delivery was not tested. Existing test-target linker
  warnings concern Xcode's XCTest frameworks requiring iOS 17 while the target
  minimum is 16; feature sources compile without concurrency warnings.
- One UI runner was killed before connection; retry ran normally. UI selector
  fixes addressed duplicate delete labels and scrolling to offscreen form rows.
