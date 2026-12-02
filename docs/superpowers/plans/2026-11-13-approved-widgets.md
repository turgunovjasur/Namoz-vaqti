# Approved Widgets Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Ship the approved eleven widget layouts and verify real data, routing and rendering.
**Architecture:** Four static WidgetKit configurations share native content views and a version-compatible App Group snapshot. The app publishes delivered advice and bounded reminder occurrences. Each provider is fixed to one module and schedules changes at content boundaries.
**Tech Stack:** SwiftUI, WidgetKit, Foundation, existing command-line Swift checks and XCTest.
**Spec:** docs/superpowers/specs/2026-11-13-approved-widgets.md

## Global Constraints
- Preserve unrelated dirty work in place; no blanket reset, staging or commit.
- User already authorized implementation and testing; execute inline without another approval gate.
- Exactly 3+2+3+3 home-screen sizes, no Qori, no financial snapshots.
- Existing app minimum iOS 16; iOS 18+ dynamic minute-only formatting.

## Review Focus
- Future/read advice and future reminders must not inflate count or appear early.
- Midnight, recurring reminders, old one-time reminders and prayer offsets retain newest elapsed events.
- Disabled modules never fetch schedules or leak stale private snapshot content.
- Cold/warm add-entry URLs reach the editor and can be reopened after cancellation.
- Long text, empty states and large text do not clip or invent sample data in real widgets.

## Tasks
- [x] 1. Add failing Foundation checks in Tests/WidgetChecks.swift for size inventory, snapshot migration/privacy, advice visibility/count, reminder ordering and countdown boundaries; add reminder occurrence coverage. Implement AppModules.swift snapshot contracts and Reminder.swift widget occurrences. Run checks RED then GREEN.
- [x] 2. Replace cursor provider with fixed-module providers in QoriWidget/NextPrayerWidget.swift; test disabled reads, date boundaries and independent kinds in DashboardProviderChecks.swift. Render approved layouts in Shared/Modules/DashboardWidgetContent.swift and minute-only system format.
- [x] 3. Publish reminder/advice snapshots from QoriApp.swift; add guarded Hisob add URL in MenuStore/HisobView. Update in-app gallery using the same components and expose it from settings.
- [x] 4. Build signed simulator app; run ios/scripts/check.sh and targeted UI tests for add routing/gallery. Render all sizes with real shared SwiftUI views and inspect screenshots. Run a fresh review, fix material findings and write verification notes.

## Execution record
- Initial inspection: existing project has extensive unrelated uncommitted changes; implement scoped edits in place.
- Native countdown discovery: current SDK exposes dynamic TimeDataSource and DiscreteFormatStyle from iOS 18, permitting seconds-free system-driven text. Older OS uses scheduled minute text with OS-controlled refresh.

- Home-screen verification caught WidgetKit rejecting a custom format archive. The final implementation uses Foundation ComponentsFormatStyle; all countdowns use whole minutes (including 94 min).
- Fresh focused re-review after the renderer fix found no remaining material issues.

- Task 4 complete after simulator isolation and correction of the unstable reminder refresh identity. Full command-line checks passed. All 15 UI cases have passing evidence across the initial 13/15 run and a 2/2 focused rerun; latest widget appearance also passed all three widget cases. See verification/2026-11-13-approved-widgets.md for exact evidence and limitations.
