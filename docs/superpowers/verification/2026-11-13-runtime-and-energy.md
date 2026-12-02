# Runtime, background work and energy observations

The repeated reminder refresh loop was fixed by replacing nondeterministic JSON task identity with `ReminderRefreshKey: Equatable`. Identical reminder data no longer restarts the task on every render. The regression check and UI module-toggle test pass.

## Measured simulator behavior

Dedicated simulator: `3523D6A2-6161-4EB7-AA83-72787D31425C`, iOS 27.2. Debug build with XCTest attached. The idle test observed the foreground app for 70 seconds, sent it home for 75 seconds, then successfully resumed it. This spans the 60-second reminder refresh boundary. `RuntimeUITests.testIdleForegroundAndBackgroundResume` passed in 162.402 seconds; result: `/tmp/yordamchi-runtime-recheck.xcresult`.

CPU was sampled every five seconds using cumulative process CPU time; transition/startup samples were excluded. These percentages are fractions of one host CPU core, not battery percentages.

| Phase | Sample interval | CPU time increase | Average CPU | RSS start → end |
| --- | ---: | ---: | ---: | ---: |
| Idle foreground | 55.66 s | 0.29 s | 0.52% | 391 → 342 MiB |
| Background | 60.67 s | 0.00 s at sample precision | 0.00% | 349 → 327 MiB |

The background log shows UIKit snapshot/keyboard cleanup ending at 20:48:42.154, then no further Qori log activity through 20:49:56. This and CPU samples support absence of a sustained loop in this observed window; they are not a complete packet capture or proof of zero OS work. XCTest may retain developer execution assertions, so this is not a measurement of natural physical-device suspension.

The initial runtime test used blocking `Thread.sleep`, then failed its background-state assertion despite system logs and process samples showing the app in background. The runner was changed to an expectation-based wait that permits state events, with an explicit wait for background entry. The rerun passed, including resume. The failed result remains recorded in `runtime-ui.log`; it is not counted as a passing lifecycle test.

Durable evidence: `output/ui/approved-widgets-2026-11-13/recovery/runtime-recheck.log`, `runtime-recheck-summary.json`, `runtime-cpu-recheck.jsonl`, `runtime-measurements.json`, `background-recheck.log`. Initial diagnostic evidence: `runtime-cpu.jsonl`, `background-system.log`.

## Scope and limits

- Source configuration declares no background modes, background URL sessions, BGTask scheduler or location tracking. Main repeated tasks require an active scene and enabled module. Widgets read cached data; notification delivery is scheduled with the OS.
- The idle trace does not cover prolonged audio playback, large PDF rendering, unusually large reminder/ledger collections, weak connectivity, every permission combination or every screen. Audio and PDF work were reviewed statically, not energy-profiled in this trace.
- At the time of this measurement, ReminderListView used a one-second foreground TimelineView for minute-oriented content. The user subsequently requested its optimization; see [reminder refresh verification](2026-11-13-reminder-refresh.md) for that later change and its tests. The original observation was not evidence of continuing background work.
- Explicit byte/duration limits for prayer/audio responses could improve resilience to oversized responses from the fixed trusted origins. No confirmed attacker-controlled vulnerability was established.
- Simulator CPU/RSS cannot measure iPhone battery degradation, thermal behavior or daily battery consumption. No long-term physical-device battery-health guarantee is made.

## Security report

The separate offline Codex Security audit completed with no confirmed vulnerabilities in the reviewed iOS source: [generated report](/Users/mac/.codex/state/plugins/codex-security/scans/Namoz_vaqti/a275bbfe6c12af2ce1a6d62eb9e0042b410318db_20261113T153431Z_m4hr085z/report.md).

The scanner reports that working-tree contents changed during the scan and binds its report to the initial snapshot. Current widget appearance changes were reread, and the later test-runner wait adjustment is test-only. The report is not an immutable attestation of all subsequent repository edits. Its source scope excludes bundled shared content, service internals and platform decoders.

## iPhone deployment

Final Debug build succeeded, deep strict signature verification passed, and expected App Group/Keychain entitlements were observed. The existing app was updated in place on the paired iPhone 17 Pro Max; it was not uninstalled and its data was not reset. Launch succeeded. Process readback confirmed both Qori and its widget extension running from the new installation directory. Product source files were not newer than the final built code at verification.

Evidence: `iphone-build-final.log`, `iphone-signature.log`, `iphone-entitlements.plist`, `iphone-install.json`, `iphone-launch.json`, `iphone-process-readback.json` in the recovery evidence directory. This is a development-signed Debug build, not an App Store Release build. Destructive fixture UI tests were restricted to the simulator.
