# Eslatmalar: approved date browser

Approved in chat after visual iterations. Today shows only occurrences whose effective due date is today in Asia/Tashkent. `Oldinda` is ascending future time, on a bright mint surface. `Tugagan` is descending elapsed time, on a muted gray surface. Time alone moves a row between sections; there is no completion checkbox, action, strike-through, or completion history UI.

The main screen keeps the `Barchasi` entry link from the approved mock. It opens a selected-day browser initialized to today. This screen has no large title or separate filter toolbar. It has back navigation, settings, and a persistent previous-day / tappable date / next-day header with a count. Tapping the date opens a calendar sheet with a local draft, Cancel and Select. The day list includes all matching recurring and one-time occurrences, sorted by time. Past dates and dates beyond the notification scheduling horizon must work. Calendar navigation supports 2000–2100, matching the existing editor.

Retain creation, editing, deletion and notification delivery. Remove done/snooze actions from the detail and notification interfaces; retain legacy stored data without a destructive migration. Legacy completion records must not hide calendar rows. Legacy snoozed due dates remain respected. Missing prayer times must be reported rather than invented; load the selected month and adjacent months needed for midnight offsets.

Visual targets: `output/ui/eslatmalar-date-browser-2026-11-13/reference-today.png` for today and `reference-date-browser.png` in the same directory for the browser/picker. Continue native SwiftUI and the existing palette. No unrelated workspace changes or commits.

Approach: selected-day occurrence resolution, separate from future notification scheduling. Reusing the existing next-only list would lose later repetitions and historical days; exposing every repetition on the main screen would violate the today-only requirement.
