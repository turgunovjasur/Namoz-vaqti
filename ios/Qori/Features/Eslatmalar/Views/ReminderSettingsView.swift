import SwiftUI
import UserNotifications

struct ReminderSettingsView: View {
    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var notifications: ReminderNotifications
    @EnvironmentObject private var prayers: ReminderPrayerTimes
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var notificationsEnabled = true
    @State private var soundEnabled = true
    @State private var loaded = false
    @State private var saving = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Bildirishnomalar", isOn: $notificationsEnabled)
                        .accessibilityIdentifier("reminders.notifications")
                    Toggle("Bildirishnoma ovozi", isOn: $soundEnabled).disabled(!notificationsEnabled)
                        .accessibilityIdentifier("reminders.sound")
                    if notificationsEnabled && notifications.status == .denied {
                        Button("iPhone sozlamalarini ochish") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                } footer: {
                    if notificationsEnabled {
                        if notifications.status == .denied {
                            Text("Bildirishnomalarga ruxsat berilmagan.")
                        } else if let issue = notifications.issue {
                            Text(issue)
                        } else if let date = notifications.scheduledThrough {
                            Text("Eslatmalar \(ReminderCalendar.dayAndMonth(date)), soat \(ReminderCalendar.time(date)) gacha rejalashtirilgan.")
                                .foregroundStyle(Palette.mutedInk)
                        }
                    }
                    if let issue = prayers.issue { Text(issue) }
                }
                .listRowBackground(Palette.card)
                if let error = store.error {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red)
                        .font(.footnote).listRowBackground(Palette.card)
                }
            }.disabled(saving).groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
                .formHeader("Eslatma sozlamalari")
                .onAppear {
                    guard !loaded else { return }
                    notificationsEnabled = store.state.notificationsEnabled
                    soundEnabled = store.state.soundEnabled
                    loaded = true
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        FormToolbarButton("Yopish") { dismiss() }.disabled(saving).accessibilityIdentifier("reminders.settings.close")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        FormToolbarButton("Saqlash") {
                            guard store.settings(notifications: notificationsEnabled, sound: soundEnabled) else { return }
                            saving = true
                            Task {
                                if notificationsEnabled { await notifications.requestPermission() }
                                dismiss()
                            }
                        }.bold().disabled(saving || !loaded).accessibilityIdentifier("reminders.settings.save")
                    }
                }.interactiveDismissDisabled(saving)
        }.tint(Palette.green)
    }
}
