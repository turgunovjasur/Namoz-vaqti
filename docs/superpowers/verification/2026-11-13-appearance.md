# App appearance verification

Implemented a global System / Light / Dark setting with AppStorage persistence and system default. Updated shared app colors, accounting surfaces, reminder states, selection controls and filled buttons. PDF artwork is unchanged. The gallery preview retains the existing white home-screen widget style; the gallery UI follows the app setting.

- Pre-change contrast regression failed as expected: `Dark appearance must use a dark background` (`/tmp/qori-appearance-contrast-red.log`).
- Final palette checks passed on the dedicated simulator: paper/card/upcoming backgrounds, body and accent text at >= 4.5:1, and white filled-button labels at >= 4.5:1. Reproduce using `bash ios/scripts/check-appearance.sh SIMULATOR_UDID`.
- Native app/widget build and focused UI test passed: `/tmp/qori-appearance-green.xcresult`, 1 test, 0 failures. The test verifies dark/light rendered pixels in Settings, persistence after relaunch, and captures all five tabs in both modes. Xcode emitted existing simulator/test-runner warnings; no build or test failures.
- Dedicated simulator: `E0BF1997-DE1F-4FB9-9624-1EB2B9EDD9CE` (Yordamchi Appearance). This avoids interference with other active tasks using the original simulator.
- No user content, schedules, schemas or notification behavior changed. Existing workspace changes were preserved. No commit created.

- System mode verified manually: after the UI test restored System, changing simulator appearance dark → light updated the running app. Screenshots: `output/ui/appearance-2026-11-13/`.
