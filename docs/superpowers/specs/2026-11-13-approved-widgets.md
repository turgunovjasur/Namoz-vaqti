# Approved home-screen widgets

User approved the final visual board and explicitly requested implementation and tests.

- Namoz: small, medium, large. Small shows region, prayer name and time only. Medium/large align Asr above its time and Qoldi above a seconds-free countdown (24 min, or 01:34 for hours/minutes). Large includes today's schedule.
- Hisob: small/medium only; a single add-entry action, no financial values. Opens a new ledger entry directly.
- Eslatmalar: small shows latest elapsed reminder's date/time/title without note; medium adds note; large shows latest and earlier elapsed reminders. No completion controls. Future reminders must never appear early.
- Nasihat: small shows unread delivered advice count (1 ta, 2 ta), empty book icon at zero. Medium shows latest delivered text; large shows recent delivered advice. Read state must update counts.
- No Qori widget. Four independently addable kinds, eleven families in total. Preserve legacy prayer kind for installed widgets.
- Disabled modules show no private data and never become enabled through a widget link. Shared snapshots must not contain ledger totals.
- Follow approved white/emerald designs using native SwiftUI and existing local stores. Keep iOS 16 compatibility; system-driven minute-only text on iOS 18+, bounded scheduled fallback on older OS. No promise of exact WidgetKit transition timing.

Reference: output/ui/approved-widgets-2026-11-13/design.png.
