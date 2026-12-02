# Local Hisob implementation plan

User-approved spec: 1st light/mint concept, separate on-device ledger, no Telegram connection. Income/expense entry (amount, category, note, day), monthly income/expense/difference, opening balance and overall balance, searchable/filterable history, custom categories, editing/deletion with undo, expense category reports. Voice, recurring payments and export are deferred as agreed.

Visual reference: /Users/mac/.codex/generated_images/01a1c9e9-e44e-7e20-8127-c74dbc3f8d13/exec-810d102c-597b-4663-a96b-97c40cf66d9d.png

Implementation uses existing native SwiftUI iOS app, SF Symbols and system typography. Product Design web-template instructions are inapplicable to the explicitly requested existing native app. User approval of features and image authorizes implementation without another design approval.

- [x] Model/store: integer tiyin amounts, date-only entries, stable categories/IDs, atomic local JSON, no silent reset on corrupt data. Tests: decimal precision, invalid input, monthly boundaries, edit, delete/undo/expiry, custom categories, restart, write/load failure.
- [x] Native UI: fourth tab Hisob, light/mint monthly summary and grouped journal, full entry editor, history filters/search/date range, opening balance, categories, report. No mock transactions in production. Existing prayer/widgets/Qori/Nasihat unchanged.
- [x] Xcode integration, simulator interaction and visual verification, existing mobile regression checks, device build. Read-only review of scoped changes with a fresh reviewer as required by executing-plans.

Decisions: UZS only; up to two fractional digits; opening balance is a separate editable signed value; summary excludes no entries implicitly except selected month/date filters. Dates are stored as YYYY-MM-DD to preserve the user's chosen calendar day. Undo lasts 10 seconds for the latest deletion. New storage file is Application Support/Hisob/ledger.json. No broad commit while unrelated restructuring is present.
