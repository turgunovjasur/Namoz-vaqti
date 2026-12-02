# Shared prayer schedule cache

User request: the app and widget must use one cache, and schedules downloaded by
the app must be usable by the widget offline. Implement an App Group container for
both targets, with atomic region/year-month files and the existing validation.
Keep shared Keychain settings (region and offsets) unchanged. Only prayer schedule
data enters the shared container; ledger and nasihat data remain private.

Read the shared file first without network. If absent/invalid, validate and migrate
the process's old UserDefaults cache (full year-month key or month-only legacy key).
Never overwrite a valid shared schedule with stale private cache. Network downloads
write the shared file. Notify WidgetCenter after changed app-side writes, including
migration; widget-side writes do not trigger self-reload loops. Widget timeline uses
cache-first loading, with a bounded refresh age so later online reloads can refresh
corrections without waiting on every cache hit. First uncached dates still need internet.

Alternatives: shared UserDefaults would couple larger blobs to cross-process preferences
synchronization. Existing Keychain group is suitable for small settings but not growing
monthly schedules. App Group files give explicit, immediately visible atomic storage.
No UI redesign, authentication change, or new external dependency is needed.
