# Numbered hadith implementation plan

**Goal:** Show only numbered hadiths, sequentially, with complete source text and attribution; no AI.
**Spec:** User-approved rules in this chat, November 11, 2026.
**Architecture:** Add an explicit hadith extraction mode without changing generic book extraction. Rebuild the canonical iOS corpus, retain stable IDs, filter and sequence the local queue, migrate existing pending advice and remove random selection from settings.

- [x] Add extraction regression tests for prefaces, chapter introductions, cross-page attribution and explicit book ending; implement hadith mode and regenerate corpus.
- [x] Add queue/store regressions for numbered selection, legacy random preference, invalid pending sections, persistence and bookmarks; implement migration and sequential UI.
- [x] Run relevant Python and Swift checks, build iOS, inspect full corpus boundaries and update documentation.

Constraints: preserve full hadith text including narrator and attribution; no rewriting, length cap, AI calls or inferred missing hadiths. Keep generic Telegram extraction behavior. Preserve unrelated ongoing repository restructuring.

## Verification

- Extraction/source integrity: 23 targeted Python tests passed (including canonical content hashes).
- Full Python suite in sandbox: 751 passed, 178 skipped, 7 local-services failures due to process/socket permissions. Skips require PostgreSQL test configuration or PostgreSQL-specific concurrency/migrations.
- Initial local-services failures: `test_local_script_starts_both_after_migration_and_stops_both[2]`, `[15]`; `test_service_failure_stops_sibling_and_preserves_exit_code[main]`, `[admin]`; `test_failed_migration_starts_neither_service`; `test_relaunch_stops_previous_local_services_before_starting_new_ones`; `test_relaunch_frees_port_of_standalone_local_admin_and_keeps_other_project`. These run only temporary fixture services; all 7 passed when rerun with process/socket access (9.36 seconds).
- `AdviceQueueChecks`: passed (numeric order, invalid sections, legacy random preference, lifecycle).
- `NasihatChecks`: passed on host and iOS Simulator (real PDF install, full text, bookmarks, migration, stable delivery identity, interval and restart).
- `AdviceNotificationChecks`: passed on iOS Simulator.
- Xcode Qori simulator build: succeeded in `/tmp/namoz-hadith-build`; initial sandbox macro-plugin failure resolved by running with Xcode service access.
- Ruff for changed Python code and mypy for `books.py`: passed.
- Corpus regenerated reproducibly: 1,825 original references/IDs; all new texts match contiguous old source excerpts. 364 chapter prefixes and the final closing section excluded. Longest 15,110-character hadith unchanged. Manifest updated.
- No simulator app installation or physical phone update performed by this task; the parallel structure task owns simulator installation. Unrelated restructuring changes were preserved.
