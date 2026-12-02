# Eslatmalar refinement verification

User-requested changes: global notification/sound settings, reordered editor,
date auto-close, unambiguous 24-hour time, explicit multiple dates, discard on
Yopish, and today's completed reminders below pending rows.

- Native Qori + widget build: BUILD SUCCEEDED.
- Model/store checks: PASS, including legacy JSON with per-item notifications=false
  and no selectedDates, finite dates before startDate and beyond 60 days, invalid
  dates, persistence, today's history, recurrence and existing corruption guards.
- Independent read-only review: no actionable findings in model, store,
  scheduler, editor, settings and list changes.
- Date/time/multiple-date/discard UI test: PASS.
- Prayer/weekday/editor-delete UI test: PASS.
- Create/snooze/relaunch/edit/complete/delete journey and settings discard UI test:
  PASS (75.689 seconds, zero failures), `/tmp/eslatmalar-refined-final.xcresult`.
- Notification content/routing/timezone/sound/replacement checks: PASS on simulator.
- Actual editor, 24-hour picker, multiple dates, completed list and global settings
  screenshots inspected; saved in `output/ui/eslatmalar-refined-2026-11-13/`.

UI testing found that a group accessibility identifier was inherited by all
completed rows, hiding their individual identifiers. Moved that identifier to
the heading so rows retain their own stable identifiers. The visible completion
ordering was already correct; the corrected check also asserts pending-before-done.

The new calendar emits a selection action even for its already selected day,
then closes. Time has exactly two numeric wheels (00–23 and 00–59). All editor
submodals use local drafts. Tanlash only updates the unsaved parent editor;
Yopish does not update it. Settings now have an explicit Saqlash action.

Existing daily/weekly/weekday schedules remain supported. Ko‘p marta means
exact calendar dates; its selected dates do not implicitly repeat each week.
Previously saved per-item notification flags are ignored as requested, while
the global saved notification and sound preferences remain intact.

Scope: existing dirty workspace preserved; no unrelated changes reverted,
no commit or deployment. Physical-device notification delivery not tested.
