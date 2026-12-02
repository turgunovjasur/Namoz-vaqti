# Categories and offline prayer timetable

The user selected keeping used categories in history and hiding them from new entries.
Unused categories can be deleted; used categories are archived without changing entry
IDs, amounts, names or historical reports. History labels archived categories. Editing
an old entry can keep its archived category; new entries cannot use one. Pending undo
must still work. The built-in Boshqa categories remain available as fallbacks.

Income and expense each have a persistent default category. New editors and kind
changes select it; existing entries keep their category. Removing a default selects
Boshqa for that kind. Category management is available in settings and the add-category
sheet. Existing version-1 ledgers must decode without losing data.

Prayer timetable: show matching saved data immediately, refresh in the background,
and prefetch next month for the selected region. Cache keys include region, year and
month; existing cached data remains readable. Never show another region/year/day as
current. Offline with no matching saved data shows an explicit download-needed message.
No astronomical calculation or bundled invented dates. App and widget retain their
existing separate storage; sharing containers is outside this change.

Approaches: moving all used entries to Boshqa changes historical category reports;
choosing replacement categories adds friction. User chose archival. For offline use,
cache-first display plus online refresh preserves the existing schedule source and
avoids network-first delays. Initial uncached downloads still require internet.

Implementation stays in the current Swift/iOS 16 structure, with no new dependencies.
