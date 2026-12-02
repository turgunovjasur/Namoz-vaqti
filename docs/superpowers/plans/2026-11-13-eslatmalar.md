# Eslatmalar Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans to implement task-by-task.

**Goal:** Add the approved native reminders module and illustrate its complete flow.
**Architecture:** Pure occurrence model; atomic observable store; cached prayer resolver and isolated notification reconciler; SwiftUI list/editor/detail/settings; shared menu integration.
**Tech Stack:** Swift, SwiftUI, Foundation, UserNotifications, XCTest.
**Spec:** docs/superpowers/specs/2026-11-13-eslatmalar-design.md

## Global Constraints
iOS 16+, Uzbek Latin, existing cream/green Palette, Asia/Tashkent calendar, private local storage, no dependencies or sample user data in production.

## Review Focus
- Recurrence completion/snooze identity across midnight and relaunch.
- Missing/replaced region timetable must not leave incorrect notifications.
- Notification permission denial and competing queues.
- Corrupt files and failed writes preserve existing data.
- Existing menu preferences migrate without resetting order/primary.

### Task 1: Model and storage
- [x] Write/run failing ReminderChecks for recurrence, offsets, completion, snooze, persistence and failures.
- [x] Add Models/Reminder.swift and Services/ReminderStore.swift under ios/Qori/Features/Eslatmalar.
- [x] Run bash ios/scripts/check-reminders.sh; expect PASS.

### Task 2: Native UI and delivery
- [x] Add ReminderNotifications.swift and ReminderPrayerTimes.swift; reconcile only own request prefix.
- [x] Add ReminderListView, ReminderEditor, ReminderDetailView and ReminderSettingsView with stable accessibility identifiers.
- [x] Integrate AppModule, app lifecycle, notification routing, settings and widget fallback; add sources to Xcode.
- [x] Build Qori on the booted simulator; expect BUILD SUCCEEDED.

### Task 3: Verification and handoff
- [x] Add/run simulator UI journey and capture real screens.
- [x] Run model/store/menu and existing relevant regression checks.
- [x] Fresh code review, fix important issues with regression coverage.
- [x] Document notification horizon and cached-prayer requirements; show mockups and actual captures.
