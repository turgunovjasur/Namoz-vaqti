# Personal menus and unified widget

Approved in conversation, including two visual mockups; user explicitly requested implementation.

All four modules (Namoz, Qori, Nasihat, Hisob) start enabled. A gear on each root
screen opens Settings > My menus. Users can toggle and reorder modules, select
one default, and save. At least one remains. Disabling the default chooses the
first remaining module. One enabled module hides the tab bar; Settings remains
reachable. Data is retained. Launch uses the chosen default. Disabled deep links
and old notification taps must not activate a module.

Disabling means stopping module work: prayer notifications AND AlarmKit alarms,
network/timer work, Nasihat generation/delivery, Quran playback/downloads. Re-enable
must not deliver a backlog. Disabled module settings are unavailable until enabled.

One unified home-screen widget, styled like approved pale mint/emerald mockup,
cycles enabled modules with previous/next buttons on iOS 17+. Disabled module is
skipped; one module hides controls/counter. Prayer uses existing shared offline
schedule. Finance shows balance and current month's totals, Qori selected-surah
summary, Nasihat latest due excerpt. Widgets deep link to the active module.
Retain iOS 16 app support; on iOS 16 widget shows default module without buttons.
Keep existing widget kind so existing installed prayer widgets also honor disabling.

No data reset, no unrelated refactor, no backend change, no commit of existing dirty work.
