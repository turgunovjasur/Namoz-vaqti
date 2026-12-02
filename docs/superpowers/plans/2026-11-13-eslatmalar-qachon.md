# Unified Qachon editor plan

Approved requirement: replace separate Sana/Takrorlash rows with one Qachon row. New reminders default to Bugun (one time), including near midnight. Time remains separate. Qachon opens Bugun, Boshqa sana, Har kuni, Har hafta, Hafta kunlari, Bir nechta sana. Single dates use a calendar; weekdays and multiple dates use local drafts with explicit selection. Closing any picker must preserve the unsaved parent; saving the editor persists changes. Existing reminders retain their schedules when merely opened/edited. Explicit new recurring selections start today in Asia/Tashkent.

Visual target: generated exec-0cfae8c6-f565-4345-8ff1-1dcab9908223.png from this chat (editor plus unified selector). Preserve existing warm ivory/green native UI and notification/time features. No schema migration or unrelated edits.

- [x] Add model regression checks: new draft near midnight stays today; recurrence choice resets an explicitly chosen future date to today; selection summaries; preserve existing weekly anchor on unchanged selection.
- [x] Implement model helpers and replace editor rows with Qachon + Vaqt. Replace old date/repeat pickers with one selector and subordinate calendar/weekday panels, preserving draft isolation.
- [x] Update UI journeys for default, alternate date, daily/weekly, weekdays, multiple dates, cancellation, time/prayer settings, persistence and deletion. Run scoped model checks, native build, iOS checks and simulator UI tests.
- [x] Inspect real screenshots and scoped review. Confirm existing user reminders remain unchanged, record verification, leave updated app installed.
