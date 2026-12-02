# Eslatmalar Date Browser Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Implement the approved informational today list and calendar browser.
**Architecture:** Add a pure per-day resolver alongside the existing notification scheduler. Reuse the month grid, palette, editor and store. Load prayer months required by the visible date.
**Tech Stack:** SwiftUI, Foundation, UserNotifications, existing Swift executable checks and XCTest UI suite.
**Spec:** docs/superpowers/specs/2026-11-13-eslatmalar-date-browser.md

## Global Constraints
- Exact section copy: `Oldinda`, `Tugagan`.
- No completion controls; no separate filter toolbar or large browser title.
- Asia/Tashkent dates; preserve existing reminder JSON and unrelated workspace changes.

## Review Focus
- Weekday recurrence must show on past/future matching dates, not just the next occurrence.
- Exactly due now belongs to elapsed; a midnight rollover must stop showing yesterday.
- Legacy completed entries remain visible and snoozes appear only on their effective day.
- Prayer offsets can cross either midnight; missing schedules never become fabricated times.
- Date picker cancel/confirm and month/year transitions must work without editing reminder data.

### Task 1: Date resolution
**Files:** Reminder.swift, Tests/ReminderChecks.swift.
**Interface:** `ReminderSchedule.day(state:on:prayerTime:) -> ReminderDaySchedule` with `events`, `unresolved`, `upcoming(at:)`, `elapsed(at:)`.
- [x] Add literal fixture tests for recurrence, partitioning, completion compatibility, effective-day snoozes, missing prayer times and offsets in both directions. Run check-reminders.sh and observe failure.
- [x] Implement pure date resolution and rerun checks to PASS.

### Task 2: Native UI and notification actions
**Files:** ReminderListView.swift, ReminderDetailView.swift, ReminderPrayerTimes.swift, ReminderNotifications.swift, QoriApp.swift, ReminderUITests.swift.
- [x] Replace filter/history UI with timed sections and date browser; reuse month grid in a draft calendar sheet.
- [x] Load visible prayer months and remove completion/snooze entry points, including notification actions.
- [x] Update UI journey to verify date navigation, cancel/select, recurrence visibility and editing without completion controls.

### Task 3: Verification
- [x] Run model checks, existing iOS check script, native build and reminder UI tests.
- [x] Inspect simulator today/browser/picker with existing user reminders; verify saved data is preserved.
- [x] Review scoped diff against the baseline and record outcomes in verification documentation.
