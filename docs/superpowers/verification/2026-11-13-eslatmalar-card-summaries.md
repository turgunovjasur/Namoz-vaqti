# Reminder card schedule summaries

Reminder cards now reuse the Qachon heading and detail formatting. The heading is medium-weight primary text, with selected dates or weekday abbreviations in smaller secondary text beneath it. The shared card summary is used for today, the date browser and missing-prayer-schedule cards. Existing elapsed/upcoming colors and time badges remain intact.

- `bash ios/scripts/check-reminders.sh` passes (`/tmp/eslatmalar-card-model.log`), including literal weekday, grouped-date and cross-year formatting expectations plus schedule/store regressions.
- UI regression reproduced the old heading mismatch in `/tmp/eslatmalar-card-red.xcresult` before implementation.
- Simulator screenshots and card assertions verify multiple dates in today and the date browser. The existing five-weekday reminder was visually inspected in both views: `Haftada 5 kun` with `Du, Se, Ch, Pa, Ju kunlari` below it. A one-time elapsed card also shows its date detail.
- Intermediate combined UI attempts failed while automating weekday switches. The final automated test focuses on date-card presentation, with weekday formatting covered by model checks and the actual existing-card screenshots.
- A later UI run passed its card assertions but encountered an Xcode DTXMessage error during app relaunch in teardown. The interrupted runner was stopped; its exact temporary reminder ID was removed after backing up the JSON. Original two reminders, history and settings compared equal to the original backup after Set-order normalization. Cleanup no longer relaunches the app.
- No reminder schema, scheduling, completion controls or unrelated source files were changed.
- Final automated rerun (`/tmp/eslatmalar-card-clean.log`) built the updated app, but XCTest lost its connection to the app during startup before creating any data. The stalled runner was stopped. This run is not reported as passing. Model checks and the earlier successful card assertions/visual inspections remain the verification evidence.
- Final simulator JSON compared equal to the original backup: two original reminders, history and settings; no temporary test reminders remain.
- Inspected screenshots saved in `output/ui/eslatmalar-card-summaries-2026-11-13/today.png` and `date-browser.png`. `git diff --check` passes. No commit or deployment.
- The simulator was found shut down after the runtime failure; bootstatus completed successfully and the installed app was reopened through its Eslatmalar deep link.
