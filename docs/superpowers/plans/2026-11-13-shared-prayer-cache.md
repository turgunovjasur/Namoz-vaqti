# Shared Prayer Cache Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans for native implementation and one final independent review.

**Goal:** A schedule downloaded in the app is immediately readable offline by its widget.
**Architecture:** App Group atomic files with validation and legacy migration, plus reload requests after app-side writes.
**Tech Stack:** Swift/Foundation, WidgetKit, existing signed iOS simulator build.
**Spec:** docs/superpowers/specs/2026-11-13-shared-prayer-cache-design.md

## Global Constraints
- iOS 16 minimum, no new dependencies.
- Preserve unrelated dirty checkout work; no bulk commits or resets.
- Validate region, year/month, requested day before use or migration.
- Keep shared widget settings and private account data unchanged.

## Review Focus
- App and extension receive the identical App Group entitlement and real container path.
- Old caches migrate without stale data replacing valid shared data.
- Atomic failed writes retain readable previous data; notifications occur only after changed successful writes.
- Widget offline reads must not depend on its former private preferences or a successful network request.
- Future month/year boundaries, cancellation, malformed data and changed region retain existing guards.

### Task 1: Storage and loader
- [x] Add a failing cross-consumer regression: app loads online with private defaults A; widget reads offline with distinct defaults B and same shared directory.
- [x] Add Shared/Prayer/PrayerScheduleCache.swift with atomic per-month files, injectable directory/change callback and production App Group location.
- [x] Update PrayerMonth to prefer shared data, import validated old caches and write downloads to shared storage.
- [x] Extend offline checks for migration priority, corrupt shared data, changed-write callbacks, failure preservation and independent readers. Run Swift checks.

### Task 2: App/extension integration
- [x] Add shared entitlement and both target source memberships; preserve existing Keychain group.
- [x] Reload widget timelines after changed app writes, prevent widget self-reload, and make widget return available saved data promptly while retaining bounded online freshness.
- [x] Build signed app/widget; validate both installed targets resolve the same container and use it across separate processes.

### Completion
- [x] Update mobile checks and README. Run full mobile regression checks.
- [x] Independent read-only review, fix material issues, record verification.

## Decisions
- Native implementation in existing checkout; user's precise request authorizes shared schedule storage.
- App Group files chosen for immediate cross-process visibility; private UserDefaults retained only for legacy migration fallback.
