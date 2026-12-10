import SwiftUI

struct ReminderDetailView: View {
    let occurrence: ReminderOccurrence
    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var prayers: ReminderPrayerTimes
    @Environment(\.dismiss) private var dismiss
    @State private var edit = false
    @State private var deleting = false
    @State private var edited = false
    private var current: ReminderOccurrence {
        ReminderSchedule.day(state: store.state, on: occurrence.due, prayerTime: prayers.time).events.first { $0.id == occurrence.id } ?? occurrence
    }
    var body: some View {
        NavigationStack {
            let event = current
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(event.reminder.title).font(.title2.bold()).foregroundStyle(Palette.ink)
                        if !event.reminder.note.isEmpty { Text(event.reminder.note).foregroundStyle(.secondary) }
                    }.padding(.vertical, 4)
                }.listRowBackground(Palette.card)
                Section("Jadval") {
                    LabeledContent("Sana", value: displayDate(event.due))
                    LabeledContent("Vaqt", value: ReminderCalendar.time(event.due))
                        .monospacedDigit()
                    if event.reminder.timeKind == .prayer {
                        LabeledContent("Namozga nisbatan", value: event.reminder.timingLabel)
                    }
                    LabeledContent("Takrorlanishi", value: event.reminder.repeatLabel)
                    if event.reminder.repeatRule == .dates {
                        Text(event.reminder.whenSubtitle()).font(.footnote).foregroundStyle(.secondary)
                    }
                }.listRowBackground(Palette.card)
                Section {
                    Button { edit = true } label: { Label("Tahrirlash", systemImage: "pencil") }
                        .accessibilityIdentifier("reminders.edit")
                    Button(role: .destructive) { deleting = true } label: { Label("O‘chirish", systemImage: "trash") }
                        .accessibilityIdentifier("reminders.delete")
                }.listRowBackground(Palette.card)
                if let error = store.error {
                    Label(error, systemImage: "exclamationmark.circle").font(.footnote)
                        .foregroundStyle(.red).listRowBackground(Palette.card)
                }
            }.groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
                .formHeader("Eslatma", hasTrailingAction: false)
                .toolbar { SheetCloseAction { dismiss() } }
                .sheet(isPresented: $edit, onDismiss: { if edited { dismiss() } }) {
                    ReminderEditor(item: current.reminder, onSaved: { edited = true })
                }
                .confirmationDialog("Eslatma o‘chirilsinmi?", isPresented: $deleting, titleVisibility: .visible) {
                    Button("O‘chirish", role: .destructive) { if store.delete(occurrence.reminder.id) { dismiss() } }
                    Button("Bekor qilish", role: .cancel) {}
                } message: { Text("Eslatma va uning kelgusi takrorlanishlari o‘chadi.") }
        }.tint(Palette.green)
    }
    private func displayDate(_ date: Date) -> String {
        let calendar = ReminderCalendar.calendar
        let label = ReminderCalendar.label(date)
        return calendar.isDate(date, equalTo: Date(), toGranularity: .year) ? label : "\(label) \(calendar.component(.year, from: date))"
    }
}
