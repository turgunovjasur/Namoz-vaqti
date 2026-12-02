# Eslatmalar — selected list design

The user selected the first cream/green list concept and explicitly requested implementation plus drawings of all proposed features. Native SwiftUI, iOS 16+, Uzbek Latin copy, existing Palette and menu infrastructure. No server or Telegram integration.

## Approach
The alternatives shown were a simple list, weekly agenda, and next-reminder focus screen. The user selected the simple list: Bugun / Rejalangan / Barchasi, time badges, completion circles, collapsed history, and a bottom add button. Supporting drawings cover the editor, recurrence, prayer-relative time, actions, history and settings.

## Behavior
- Title and optional note; start date; fixed time or selected prayer with signed minute offset; once/daily/weekly/custom weekdays; per-item notifications.
- Schedule uses Asia/Tashkent, matching existing prayer times. Prayer-relative reminders use the selected region, cached timetable and prayer corrections. Missing schedules are explicitly shown; never invent a time.
- Complete a specific occurrence, keep a title/date history snapshot, and keep recurring schedules active. Snooze an occurrence by 10 minutes, one hour, or until tomorrow. Preserve its identity across refresh and relaunch. Editing/deleting are explicit actions; deleting requires confirmation.
- Bugun includes overdue one-time/snoozed items. Rejalangan shows future days; Barchasi shows all active reminders and history. Recurring missed days do not accumulate a backlog. A row shows the next outstanding occurrence per reminder.
- Atomic, protected private JSON storage. Fail closed on corrupt/unsupported data. Permission denial must not prevent saving. All permission and scheduling issues are visible.
- Bounded rolling local-notification queue, refreshed on foreground, settings/data/timetable changes. Show the actual scheduling horizon and need to reopen; no promise of indefinite background execution. Prayer, advice and personal queues must coexist without exceeding the app budget.
- Add a fifth configurable menu, settings entry and deep link. Widget offers a private-data-free link to the new module.

## Validation
Deterministic model/store tests: recurrence boundaries, selected weekdays, midnight prayer offset, missing schedule, completed occurrence exclusion, snooze, persistence, corruption, failed writes, edit/delete. Native simulator build and UI tests covering creation/editing/completion/filtering/settings; capture actual screens. Existing menu/prayer/advice checks remain green.

Implementation stays in the current dirty workspace to preserve the existing in-progress mobile architecture; do not commit unrelated work.

## User-requested refinement
Notification and sound controls are global only; legacy per-item notification flags
are ignored when decoding old data. Editor order is title, note, date, time,
repeat. Date selection closes its calendar immediately, including tapping the
already selected day. Time uses explicit 00–23 and 00–59 wheels with no AM/PM.
Default is Bir marta; Ko‘p marta stores a set of exact calendar dates, independent
of the start-date lower bound. Existing daily/weekly/weekday rules remain valid.
Every reminder modal has Yopish, which discards its local edits. Nested selectors
use Tanlash to apply to the unsaved editor; only Saqlash persists. Settings also
stage changes until Saqlash. Today's completions are visible without expanding
history, struck through, below all unfinished rows; each group is time sorted.
