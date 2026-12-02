# Personal Menus Implementation Plan

> Use superpowers:executing-plans; implement inline and request one final independent review.

**Goal:** User-controlled modules/default page and unified enabled-module widget.
**Architecture:** Atomic App Group preferences are read by app and widget. App service gates cancel work and reconcile notifications. Only small widget display snapshots are shared; private ledgers/books remain private.
**Tech Stack:** SwiftUI, WidgetKit/AppIntents (iOS 17+), Foundation; app minimum iOS 16.
**Spec:** docs/superpowers/specs/2026-11-13-personal-menus.md

## Global constraints
- Preserve existing dirty checkout. No commits/reset or migration of unrelated data.
- Existing widget kind retained; iOS 16 gets default-module static fallback.
- Defaults all enabled, Namoz default until user selects another.

## Review focus
- Disable while an async add/download is suspended: no new work survives cleanup.
- Disable/relaunch/re-enable: scheduled Nasihat must not accumulate catch-up deliveries.
- Shared preferences and cursor tolerate stale/disabled selections and concurrent reads.
- Gear reachable with one module, default removal, save/cancel and reorder persistence.
- Widget uses real aggregates, does not leak disabled content or load disabled prayer data.

### Task 1: Shared selection and persistence
- [x] RED standalone checks for defaults, last-module guard, default fallback, ordering, cursor wrap, disabled routes, atomic persistence.
- [x] Implement Shared/Modules/AppModules.swift with AppModule, MenuPreferences and SharedDashboardStore.
- [x] GREEN standalone checks and serialization checks.

### Task 2: Module lifecycle and settings
- [x] RED queue suspension test (future deliveries retained/rebased; no backlog).
- [x] Gate PrayerAlerts/AdviceNotifications tasks, cleanup delivered/pending and AlarmKit, gate NasihatStore and cancel installs, stop reader on removal.
- [x] Create app MenuStore, Settings and MyMenus views, dynamic tabs and shared root gear.
- [x] Persist with visible save errors and apply service state before dismissing settings. Existing data retained.
- [x] Verify queue tests, disabled notification checks, app compile.

### Task 3: Unified widget
- [x] Add data snapshot and pure selection/data checks.
- [x] Replace widget provider/view while keeping kind; AppIntent previous/next, no controls on single-module/iOS16/lockscreen.
- [x] Publish finance/Qori/Nasihat summaries from app; real prayer shared cache remains.
- [x] Verify app+extension build and separate-process shared state.

### Task 4: Integration and review
- [x] Add UI checks for settings, save/cancel, single-tab, disabled link, relaunch/default persistence.
- [x] Run full mobile script, simulator UI checks, inspect rendered screenshots.
- [x] One independent review; resolve material findings with regression verification.
- [x] Update README/evidence and install/open final app.

## Execution ledger
- Approved design and direct execution request replace further approval gates.
- Native execution in existing working checkout preserves prior uncommitted app work; baseline snapshot /tmp/namoz-menus-before/ios. No commits.

- Review fixes: widget now reads only shared cached schedules (no extension network task), and resolves the latest cursor/default after data reads. Regression test with the old captured-selection implementation failed as expected; fixed provider passes.
- UI verification caught missing sheet environment and edit-mode interactions. Sheet now receives app environment; primary selection has an explicit picker screen outside editing mode. Native toggle interactions and save/cancel covered by UI tests.
- Gallery uses the same shared DashboardWidgetContent as the extension to avoid outdated previews.

- Final integration preserves the concurrently added Eslatmalar module. Five-module core checks passed; reorder passed in namoz-menus-five-final; save/cancel/default and actual widget cycle/disable passed in namoz-menus-isolated-final after serializing simulator use.
