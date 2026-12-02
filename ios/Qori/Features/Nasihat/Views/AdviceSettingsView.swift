import SwiftUI

struct AdviceSettingsView: View {
    @EnvironmentObject private var store: NasihatStore
    @EnvironmentObject private var notifications: AdviceNotifications
    @Environment(\.dismiss) private var dismiss
    @State private var draft = AdvicePreferences()
    @State private var loaded = false
    @State private var saving = false
    var body: some View {
        Form {
            if !store.isReady {
                if let error = store.error { Label(error, systemImage: "exclamationmark.triangle") }
                else { ProgressView("Kitoblar ochilmoqda…") }
            } else if loaded {
                scheduleSection
                notificationSection
                sourcesSection
            }
        }
        .disabled(saving)
        .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
        .formHeader("Nasihat sozlamalari")
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { FormToolbarButton("Yopish") { dismiss() }.disabled(saving) }
            ToolbarItem(placement: .confirmationAction) {
                FormToolbarButton("Saqlash") {
                    saving = true
                    Task {
                        if draft.notificationsEnabled { await notifications.requestPermission() }
                        if store.savePreferences(draft) { dismiss() }
                        saving = false
                    }
                }.bold().disabled(!loaded || !store.isReady || saving)
            }
        }
        .task(id: store.isReady) {
            guard store.isReady, !loaded else { return }
            draft = store.state.preferences
            loaded = true
        }
    }

    private var scheduleSection: some View {
        Section {
            Picker("Takrorlanishi", selection: $draft.hours) {
                let intervals = Set([1, 2, 4, 6, 8, 12, 24, store.state.preferences.hours]).sorted()
                ForEach(intervals, id: \.self) { Text("Har \($0) soatda").tag($0) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("nasihat.interval")
            DatePicker("Boshlanishi", selection: timeBinding(\.startMinute), displayedComponents: .hourAndMinute)
                .accessibilityIdentifier("nasihat.schedule.start")
            DatePicker("Tugashi", selection: timeBinding(\.endMinute), displayedComponents: .hourAndMinute)
                .accessibilityIdentifier("nasihat.schedule.end")
        } header: {
            Text("Nasihat jadvali")
        } footer: {
            if draft.startMinute == draft.endMinute {
                Text("Nasihatlar sutka davomida keladi.")
            } else if draft.startMinute > draft.endMinute {
                Text("Oraliq keyingi kuni tugaydi.")
            }
        }
        .environment(\.locale, Locale(identifier: "uz_Latn_UZ"))
        .listRowBackground(Palette.card)
    }

    private var notificationSection: some View {
        Section {
            Toggle("Bildirishnoma yuborish", isOn: $draft.notificationsEnabled)
            if draft.notificationsEnabled {
                Toggle("Ovoz", isOn: $draft.soundEnabled)
                if notifications.status == .denied {
                    Link("iPhone sozlamalarini ochish", destination: URL(string: UIApplication.openSettingsURLString)!)
                } else if notifications.status == .notDetermined {
                    Button("Bildirishnomalarga ruxsat berish") { Task { await notifications.requestPermission() } }
                }
            }
        } header: {
            Text("Bildirishnomalar")
        } footer: {
            if !draft.notificationsEnabled {
                Text("Nasihatlar ilovada jadval bo‘yicha keladi.")
            } else if notifications.status == .denied {
                Text("iPhone sozlamalarida bildirishnomaga ruxsat bering.")
            }
        }
        .listRowBackground(Palette.card)
    }

    private var sourcesSection: some View {
        Section {
            ForEach(store.books.filter { store.downloaded.contains($0.id) }) { book in
                Toggle(book.title, isOn: Binding(get: { draft.selectedBooks.contains(book.id) }, set: { selected in
                    if selected { draft.selectedBooks.insert(book.id) }
                    else { draft.selectedBooks.remove(book.id) }
                }))
            }
            NavigationLink("Manbalarni ochish") { AdviceCatalogView(openedFromSettings: true).toolbar(.hidden, for: .tabBar) }
        } header: {
            Text("Nasihat manbalari")
        } footer: {
            if store.downloaded.isEmpty {
                Text("Manbani tanlash uchun avval kitob yuklab oling.")
            } else if draft.selectedBooks.isEmpty {
                Text("Nasihat olish uchun kamida bitta manbani tanlang.")
            } else if draft.selectedBooks.count > 1 {
                Text("Nasihatlar tanlangan kitoblardan navbat bilan keladi.")
            }
        }
        .listRowBackground(Palette.card)
    }

    private func timeBinding(_ key: WritableKeyPath<AdvicePreferences, Int>) -> Binding<Date> {
        Binding(get: {
            let minute = draft[keyPath: key]
            return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            draft[keyPath: key] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        })
    }
}

