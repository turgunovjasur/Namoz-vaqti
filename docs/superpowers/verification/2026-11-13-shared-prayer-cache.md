# Shared prayer cache verification — 2026-11-13

## Result

The app and widget now read/write the same region/year/month JSON files in
`group.uz.namozvaqti.Qori/Library/Application Support/PrayerSchedules`.
Validated legacy private caches migrate on access. Changed app writes request a
WidgetKit timeline reload. Fresh widget cache reads do not require a network call;
after six hours, a failed refresh falls back to the saved schedule.

## Evidence

- Signed Debug app and widget build succeeded using Xcode's iOS 27.2 simulator SDK,
  destination `D598F8EE-1163-467E-B5E2-D1B2B7DEAE1D` (iPhone 18 Pro).
  Build log: `/tmp/namoz-shared-cache-final-build.log`.
- `bash ios/scripts/check.sh D598F8EE-1163-467E-B5E2-D1B2B7DEAE1D
  /tmp/namoz-shared-cache-build/Build/Products/Debug-iphonesimulator/Qori.app`
  exited 0. All seven mobile regression groups passed, followed by the shared
  container integration check. Log: `/tmp/namoz-shared-cache-final-checks.log`.
- The integration check extracted actual app/extension simulator entitlements
  from their built Mach-O sections. Two separately signed processes using those
  entitlements resolved the same App Group container. The first downloaded a
  fixture through the production loader; the second read the identical JSON file
  with empty private preferences and network requests configured to fail.
  The unique test schedule was removed afterwards.
- Offline checks cover separate app/widget readers, migration precedence, invalid
  responses, region/date/year validation, next month, stale-cache refresh and
  offline fallback, unchanged response freshness, cancellation, failed writes,
  safe filenames and change notifications.
- `plutil -lint` passed for the entitlement and Xcode project; `git diff --check`
  passed. The final build was installed and launched on the simulator.

## Independent review and fixes

A read-only reviewer found two material issues. Both received failing regression
checks before the fixes and passed afterwards:

1. A concurrent online write could be overwritten during legacy migration.
   Migration now rechecks the shared file under the same cross-process file lock
   used by all writes, preserving the newer shared schedule.
2. A storage failure could discard a valid network response and display an older
   private schedule. Persistence is now best effort after successful validation;
   the online result remains usable. The app only displays the offline-available
   label when the displayed day's values are present in its readable cache.

## Scope of verification

Verified native simulator builds, storage behavior and separate-process reads.
Physical-device provisioning and actual WidgetKit refresh delivery timing were
not tested; iOS controls that timing. Both physical-device provisioning profiles
must include the documented App Group capability. No unrelated working-tree
changes were reset or committed.
