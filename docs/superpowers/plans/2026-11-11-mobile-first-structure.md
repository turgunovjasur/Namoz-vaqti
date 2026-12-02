# Mobile-first structure implementation plan

> Execute inline with superpowers:executing-plans; user approved the preceding structural review and requested implementation.

**Goal:** Make the iOS app independent of Telegram source paths while preserving current behavior and stored data.
**Architecture:** Keep one repository, existing Xcode targets and Python entrypoints. Organize iOS by feature, isolate Telegram presentation, and package canonical shared content independently.
**Tech stack:** SwiftUI/WidgetKit, Python/setuptools, existing React admin.
**Spec:** User's November 11 request: separate mobile, Telegram and shared resources, prioritize mobile, preserve working functions.

## Constraints and decisions
- Keep bundle IDs, widget kind, entitlements, URL schemes, notification IDs, storage keys and file formats unchanged.
- Keep `ios/Qori.xcodeproj`, scheme `Qori`, Python `namoz_bot.main`/`admin` entrypoints. No new backend or sync feature.
- Canonical content lives in `shared/yordamchi_content/`; setuptools packages it for installed Telegram deployments and Xcode copies it directly into the app bundle with existing filenames.
- Move Telegram handlers into `presentation/telegram`; leave backend application/domain/infrastructure and admin API in place. Move Qori SQL adapter into infrastructure, HTML renderer into Telegram presentation, corpus loader into infrastructure.
- Split Nasihat screens and App/library/theme without changing their bodies. Shared widget code and prayer models live under `ios/Shared/Prayer`.
- Work in current clean checkout based on `a275bbf`; no deployment or automatic phone update.

## Review focus
- Bundled resource bytes and names stay identical; Python wheel works outside checkout.
- Xcode references have no Telegram source dependency and both app/widget compile.
- Cross-file Swift access changes do not lose navigation, PDF positioning or settings behavior.
- Python import and monkeypatch paths are migrated; admin entrypoint remains valid.
- Existing saved state and pending notifications survive installing the refactored simulator build.

## Tasks
- [x] 1. Add resource/package boundary checks; move content and update Python packaging/Docker/Xcode references. Verify corpus and HTML tests and installed wheel.
- [x] 2. Organize Swift feature folders and shared widget files; split large UI files. Add reproducible mobile check script, build device/simulator and run queue/store/notification/widget checks.
- [x] 3. Isolate Telegram presentation and migrate imports/tests. Run Python suite and admin build.
- [x] 4. Update architecture/build docs. Inspect simulator on existing data, compare source/resource invariants and obtain fresh scoped review.

## Execution record
Ruling: Prior user approval covers this mechanical refactor; no second design approval is needed. No feature behavior or persistence migration is intended.
Ruling: Resource packaging and current regression suites provide behavior coverage; do not add tests that simply mirror every file move.


## Verification record
- Shared resource tests failed before the independent resource package existed, then passed. Canonical content is packaged via setuptools and imported via importlib.resources.
- Isolated wheel built from fresh source copy; outside repository, packaged corpus (114 surahs/6236 verses), embedded font HTML and main/admin imports passed. Both Dockerfiles and allowlisted Docker context include shared.
- Python suite: 758 passed, 178 skipped (primarily PostgreSQL-specific tests without test database). After concurrent book changes, targeted content/book suite: 22 passed. Ruff src/tests: clean.
- Simulator and generic iPhone builds succeeded. Xcode references resolve, build settings and resource bundle names preserved; no source reference to Telegram remains.
- Mobile check script: queue, widget, complete bundled Quran/font/regions, Nasihat install/persistence/migration and notification routing/content checks all PASS.
- All 14 mechanically moved Swift logic files outside concurrent hadith changes match baseline bytes. Quran/font/prayer bundled assets match the previously installed iPhone build byte-for-byte.
- Existing simulator app upgraded: seven non-cache user preferences and bookmarks unchanged. Namoz, existing Fotiha selection, Arabic/translation rendering, Nasihat and settings navigation inspected in native UI. Existing Home Screen widget displayed real schedule.
- Fresh read-only reviewer found no important structural regression. Reviewer confirmed Xcode target membership, resource paths, Swift split bodies, Python import migration and Docker packaging. Runtime tests above were performed by the implementer.
- Limits: physical iPhone not updated in this refactor; real alarm delivery and Bluetooth audio were not re-tested. Their implementation and identifiers were moved unchanged.

Ruling: Concurrent authorized chat “Nasihatlarni manbadan filtrlash” modified hadith filtering, queue migration, tests and canonical corpus during refactor. User explicitly authorized coordination. Those changes were preserved; that chat owns the functional behavior and corpus manifest update. Initial mobile queue check encountered its intentional RED test; final combined mobile suite passed after implementation. These functional changes are not attributed to the structural refactor.
Ruling: No broad staging/commit while the other chat edits this checkout. Baseline remains a275bbf; current work is reviewable as local changes.
