# Categories and Offline Timetable Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans for native execution. Track completed steps below.

**Goal:** Preserve category history, support per-kind defaults, and display downloaded prayer timetables offline immediately.
**Architecture:** Backward-compatible ledger fields and atomic store mutations; cache-first PrayerMonth loading with explicit refresh and next-month prefetch from the view.
**Tech Stack:** Swift, SwiftUI, Foundation, existing standalone Swift checks and XCTest UI suite.
**Spec:** docs/superpowers/specs/2026-11-13-categories-offline-design.md

## Global Constraints
- Existing iOS 16 minimum and no new dependencies.
- Preserve the user's extensive uncommitted restructuring; edit this workspace only, no bulk commits.
- Keep archived records in reports and filters; never replace historical categories.
- Saved prayer data must match region, year/month and requested day.

## Review Focus
- Legacy ledgers missing new fields must open; failed disk writes must leave memory unchanged.
- Pending entry undo must survive category archival.
- Archived category allowed only on the entry already using it; default cannot be archived/wrong-kind.
- Month/year rollover and corrupt/mismatched cache must not produce wrong times.
- Failed/cancelled refresh must not discard a valid displayed timetable.

### Task 1: Ledger category persistence and rules
- [x] Extend ios/Tests/HisobChecks.swift for archive/delete/default persistence, historical totals, editing and undo, old JSON and failed writes; run and observe missing-feature failure.
- [x] Modify Models/Ledger.swift and Services/LedgerStore.swift: isArchived decoding default false; optional per-kind default IDs; categories(_:includeArchived:), defaultCategory(_:), setDefaultCategory(_:), deleteCategory(_:), categoryUsageCount(_:).
- [x] Run swiftc with Ledger.swift, LedgerStore.swift, HisobChecks.swift and execute; expect PASS.

### Task 2: Category interface
- [x] Modify Views/LedgerEntryEditor.swift: reusable category controls in settings/add sheet, confirmation and default marker, default editor selection, existing archived selection retention.
- [x] Modify HisobView.swift and LedgerHistoryView.swift labels/report colors so archives remain visible and correctly aggregated.
- [x] Add focused UI test for default and archive flow; build and run simulator tests if available.

### Task 3: Offline prayer loading
- [x] Add ios/Tests/PrayerOfflineChecks.swift with isolated cache/network fixtures: existing saved cache must bypass network, cold download persists, refresh error falls back, invalid dates/regions rejected, next-month data available offline.
- [x] Modify Shared/Prayer/PrayerSchedule.swift: cached data lookup, full-period keys, cache-first load with optional refresh/session/defaults dependencies.
- [x] Modify PrayerTimesView.swift: display cache first, refresh without clearing valid data, prefetch next month and explain missing offline coverage.
- [x] Add offline checks to ios/scripts/check.sh. Run targeted Swift checks, full mobile check script and build/UI checks as available.

### Completion
- [x] Update ios/README.md with category/default/offline behavior and limits.
- [x] Review changes independently; record test evidence and limitations in docs/superpowers/verification/2026-11-13-categories-offline.md.

## Progress and decisions
- Native execution; user's answer resolves the outstanding behavior choice, so no repeated approval request.
- Current workspace contains extensive user changes and untracked mobile sources. Work is limited to relevant files and a before-copy is kept in /tmp/namoz-category-offline-before for review.

- Final review corrections: reconcile category selections in open editors; retain explicit online refresh for widgets and alerts. All three UI tests and seven mobile-check groups pass.
