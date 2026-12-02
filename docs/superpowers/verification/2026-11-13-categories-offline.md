# Categories and offline timetable verification

## Scope
Used categories are archived, unused categories deleted, independent defaults persist.
Saved prayer times display before online refresh and next-month prefetch.
Existing widget/alert callers explicitly refresh online and retain offline fallback.

## Evidence so far
- Original ledger archive fixture failed: archived category appeared in new-entry choices.
- Original offline fixture failed: saved data triggered network before display.
- Updated ledger and offline standalone checks pass.
- Xcode Qori app + widget build succeeded.
- Full ios/scripts/check.sh passed all seven groups (queue, ledger, widget, offline, resources, nasihat, notifications).
- Initial UI run failed because firstMatch selected the obscured background ScrollView. Editor now has a dedicated accessibility identifier; tests target that scroll view.
- Independent review identified editor selection under nested category removal and background-consumer refresh policy. Both fixed.
- Nested-sheet UI regression reproduced a blank picker after deletion (RED); category-list changes now reconcile invalid selections while preserving allowed historical selections.
- Explicit online-refresh fixture replaces saved 05:45 with corrected 05:46; widget and alert call sites now request that refresh mode.
- Final full ios/scripts/check.sh run passed all seven groups against the rebuilt app.
- Existing create/edit/undo/history/report UI regression passed (83.552s).
- New default persistence/archive/history/edit UI regression passed (73.694s).

## Boundaries and decisions
- Current dirty checkout and unrelated user edits preserved; no commits or merges.
- User chose preserving historical category names, not migrating entries to Boshqa.
- No app/widget shared-container migration, archive restoration/renaming, calculated prayer times or bundled schedules. Those are separate features.
- No cache eviction change needed for correctness of this scope.
- Offline coverage requires a previous successful download for the requested region and date.

## Final result
- Full HisobChecks simulator UI suite: 3 tests, 0 failures (180.679s), TEST SUCCEEDED.
- Nested category removal test now passes; captured RED assertion was an empty picker label instead of the configured default.
- App/widget build and full mobile checks passed after the review fixes.
- git diff --check passed.
- Screenshots: output/ui/categories-offline-2026-11-13/.
- No unresolved review findings or deferred minor issues.
- Xcode emitted existing simulator/toolchain warnings (debugger version, accessibility duplicate classes, XCTest minimum-version mismatch); no build or test failures remain.
