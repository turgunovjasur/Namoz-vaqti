# Cross-screen refresh audit

The review covered recurring work and navigation entry points throughout the iOS app and widget extension. It found unnecessary foreground polling in Nasihat, repeated unchanged prayer-schedule publication to reminders, and timed redraws in static widget gallery previews. These were optimized without changing user-selected delivery intervals or adding background execution modes.

| Area | Finding and change |
| --- | --- |
| Nasihat | Removed the 15-second queue polling loop. The active-scene task now sleeps until the next unactivated delivery; an empty/fully delivered queue has no timer. State, permission and clock changes restart scheduling. No-op store refreshes no longer publish `now` or rewrite the queue. Already-due items left by a failed persistence operation retry with a 60-second backoff. |
| Reminder maintenance | Replaced the fixed one-minute global poll with the next due event or midnight. Prayer-linked reminders also refresh on an hourly cadence; missing prayer data retains the one-minute retry. Input changes and returning to the foreground still refresh immediately. |
| Reminder prayer data | Cached/online values are compared before publishing a revision. Identical schedules, offsets, region and error state publish nothing. Changed timetables, offsets and region clearing still propagate. |
| Widget gallery | Sample previews and the Hisob add-entry card no longer have a minute timer. Live time-dependent previews retain it. |
| Namoz | The minute timeline is needed for displayed minute countdowns and date boundaries; no per-second poll was found. Its network load is keyed by region/day/retry, not every timeline tick. |
| Hisob | No repeating display timer found. Undo expiration is a single cancellable deadline. |
| Qori | No repeating display timer found. Library load is guarded by an empty-state check. Playback and media conversion are user initiated; conversion checks cancellation and cleans temporary files. |
| PDF/cover views | Bounded appearance/loading tasks, not recurring polling. PDF destination positioning is guarded to run once. |

Significant clock and time-zone notifications reschedule long waits instead of relying on frequent polling. Apple's [significantTimeChangeNotification documentation](https://developer.apple.com/documentation/uikit/uiapplication/significanttimechangenotification) describes midnight, carrier time updates and daylight-saving changes as examples.

## Unexpected iPhone foreground switch

Two saved development launch records explicitly contain `activatedWhenStarted: true` for the user's physical iPhone, not the simulator:

- `output/ui/approved-widgets-2026-11-13/recovery/iphone-launch.json`, written at 20:51:03 on November 13, Asia/Tashkent.
- `output/ui/eslatmalar-refresh-2026-11-13/iphone-launch.json`, written at 21:10:24 on November 13, Asia/Tashkent.

These agent-issued `devicectl device process launch` commands can foreground Yordamchi while the user is in YouTube or another app. The user was informed and an apology given. They clarified that the behavior was on the physical phone, but did not establish whether it also happened outside the development sessions; no claim is made about every unobserved occurrence.

Current app source has no discovered unattended self-foregrounding call, scene-activation request or alarm open-app intent. Widget URLs, external links, settings links and notification routing are reached through user interaction. Internal menu selection is not a command to foreground an app from the background. The subsequent tests run on the dedicated simulator; the physical phone must not be remotely launched for verification.

## Tests

- Four RED reproductions captured the 15-second queue poll, unchanged Nasihat publication, minute reminder maintenance and unchanged prayer revisions (`advice-red.log`, `nasihat-red.log`, `reminder-red.log`, `prayer-red.log`).
- Full `ios/scripts/check.sh` passed after the fixes, including new deadline/empty/paused queue checks and real prayer-service change-publication checks.
- Additional real Nasihat-store test verifies delivery at its scheduled deadline and no queue rewrite between deadlines (`nasihat-delivery-checks.log`).
- Eight simulator UI cases passed with zero failures/skips in 635.636 seconds: all three menu cases, both widget cases, exact reminder due/background-resume behavior, prayer-linked reminder editing, and idle foreground/background/resume. Result: `/tmp/yordamchi-refresh-audit.xcresult`; durable evidence: `ui-tests.log`, `ui-summary.json`.
- After that build had started, permission status was added to the Nasihat scheduling identity so granting notification permission without changing preferences immediately reconciles pending requests. Both widget gallery and cold/warm deep-link tests then passed on the final build (2/2, zero failures/skips, 41.072 seconds). Evidence: `ui-final.log`, `ui-final-summary.json`; result: `/tmp/yordamchi-refresh-final.xcresult`.
- Final reminder clock-change identity check passed (`reminder-final.log`). The iPhone Debug build and strict deep signature verification passed. No product source was newer than the built code at verification.
- The final app was updated in place on the paired iPhone using **install only**, without uninstalling, resetting data or issuing a physical-device launch command. Installation succeeded; see `iphone-install.json` and `iphone-install.log`. Post-install foreground launch was deliberately not performed because it interrupts the user's current app. Simulator test launch commands target only the dedicated simulator.

Evidence directory: `output/ui/refresh-audit-2026-11-13/`. This is an execution-frequency optimization, not a measured battery-life multiplier or long-term hardware battery-health guarantee.
