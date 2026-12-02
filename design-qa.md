# Eslatmalar timeline UI verification — 2026-11-13

Source visual truth: `/Users/mac/.codex/generated_images/01a1d4a8-952c-7ad1-a366-e747b1e75bf0/exec-18695627-141f-4225-a6cd-f1dec33cd4bc.png`, with the user's subsequent full-width add-button correction.

Scope: existing native `ReminderListView`; upcoming reminders, current-time divider, elapsed reminders. No reminder switches or completion controls added. The existing full-width add action, detail navigation, date browser and schedule summaries remain.

Implementation screenshot: unavailable. The simulator capture `output/ui/eslatmalar-timeline-2026-11-13/current.png` shows SpringBoard and is rejected as UI evidence. After installation, deep-link opening timed out; direct launch succeeded, but the following navigation attempt reported simulator state `Shutdown`.

Viewport: reference uses a 390 × 844 logical layout; target simulator is iPhone 18 Pro, 1206 × 2622 native pixels. No density-normalized visual comparison or focused-region comparison was possible. Typography, spacing, colors, icon fidelity and final copy have not been visually accepted.

Checks:
- `bash ios/scripts/check-reminders.sh`: passed all three model/store check groups, including ordering, time transitions, recurrence, persistence and corruption guards.
- Native source compiled and app installation succeeded. The selected UI test run stalled before any test cases started and was interrupted; it is not a passing UI test run.
- Standalone native app/widget build: passed, exit 0; log `/tmp/eslatmalar-timeline-verify.log`.
- `git diff --check`: passed (the feature directory is already untracked in the user's working tree).

Pending: capture the actual Eslatmalar screen on a responsive simulator and compare its upcoming/current/past hierarchy and full-width button against the approved reference. Re-run the existing card-summary and date-browser UI tests.

final result: blocked

## Qori vird ekranlari · 2026-11-25

Oxirgi uch tasdiqlangan maket Qori Vird iPhone 18 Pro simulyatoridan olingan 1206 × 2622 pikselli tasvirlar bilan solishtirildi. Qatorlar bir xil kenglikka keltirildi. Qurilmaning holat satri va Qori bosh sahifasidagi ilova menyusi haqiqiy ilovaga tegishli.

- [Reja tanlash](output/ui/vird-2026-11-25/reja.jpg) ekranida ikkita rejim, muddat yoki sahifa miqdori, kunlik hajm izohi va pastdagi asosiy tugma tekshirildi.
- [Vird eslatmasi](output/ui/vird-2026-11-25/eslatma.jpg) ekranida boshlanish, tugash, takrorlanish oralig‘i va hisoblangan vaqtlar ko‘rindi. Namoz tanlagichi ilovadagi hudud va vaqt tuzatishini ko‘rsatadi.
- [O‘qish ekranlari](output/ui/vird-2026-11-25/oqish.jpg) orqali bugungi sahifalar, avvalgi kunlardan qolgan vird, Qur’on matni, tasdiqlash tugmasi va ertangi sahifalar tekshirildi. Misollardagi raqamlar sinov rejasiga tegishli.
- To‘rtta simulyator UI testi o‘tdi. Ilovani qayta ochish bajarilganlik holatini saqladi. Tizim bildirishnomasi bosilganda tegishli sahifa ochildi.

Qori vird — final result: passed
