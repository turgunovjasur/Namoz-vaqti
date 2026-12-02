import AVFAudio
import AlarmKit
import SwiftUI
import UserNotifications

struct PrayerOptionsView: View {
    let prayer: Prayer
    let day: PrayerDay
    let date: Date
    let original: PrayerPreference
    let save: (PrayerPreference) throws -> Void

    @State private var draft: PrayerPreference
    #if DEBUG
    @EnvironmentObject private var alerts: PrayerAlerts
    @State private var testTime: Date?
    #endif
    @State private var saving = false
    @State private var error: String?
    @State private var player: AVAudioPlayer?
    @State private var notificationsDenied = false
    @State private var alarmsDenied = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    init(prayer: Prayer, day: PrayerDay, date: Date, original: PrayerPreference,
         save: @escaping (PrayerPreference) throws -> Void) {
        self.prayer = prayer
        self.day = day
        self.date = date
        self.original = original
        self.save = save
        _draft = State(initialValue: original)
    }

    var body: some View {
        let time = day.instant(prayer, on: date, offset: draft.offset)
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(prayer.rawValue) vaqti").font(.subheadline)
                        Text(PrayerClock.time(time)).font(.system(size: 40, weight: .bold)).monospacedDigit()
                            .foregroundStyle(Palette.green)
                            .accessibilityIdentifier("prayer.adjustedTime")
                        if draft.offset != 0, let scheduled = day.times[prayer] {
                            Text("Jadval bo‘yicha \(scheduled)").font(.footnote).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 4)
                    Stepper(value: $draft.offset, in: -30...30) {
                        LabeledContent("Vaqtni surish", value: "\(draft.offset > 0 ? "+" : "")\(draft.offset) daq")
                    }
                }.listRowBackground(Palette.card)
                Section {
                    Picker("Oldindan eslatish", selection: $draft.reminder) {
                        Text("O‘chiq").tag(0)
                        ForEach([5, 10, 15, 30], id: \.self) { minutes in
                            Text("\(minutes) daqiqa oldin").tag(minutes)
                        }
                    }.accessibilityIdentifier("prayer.reminder")
                    if draft.reminder > 0 {
                        Label("Eslatma \(PrayerClock.time(time.addingTimeInterval(Double(-60 * draft.reminder)))) da keladi.", systemImage: "bell")
                            .font(.subheadline).foregroundStyle(Palette.green)
                    }
                    Picker("Namoz vaqtidagi signal", selection: $draft.signal) {
                        ForEach(PrayerSignal.allCases, id: \.self) { signal in
                            if signal != .alarm || PrayerAlerts.supportsAlarms {
                                Text(signal.title).tag(signal)
                            }
                        }
                    }.accessibilityIdentifier("prayer.signal")
                    if draft.signal == .chime {
                        Button { preview() } label: { Label("Ovozni tinglash", systemImage: "play.circle") }
                    }
                }
                .pickerStyle(.menu)
                .listRowBackground(Palette.card)
                #if DEBUG
                if #available(iOS 26, *), ProcessInfo.processInfo.arguments.contains("-testPrayerAlarm") {
                    Section("Telefonda tekshirish") {
                        Button("1 daqiqadan keyin signalni sinash") {
                            Task { @MainActor in
                                guard !saving else { return }
                                saving = true
                                defer { saving = false }
                                do {
                                    testTime = try await alerts.testAlarm(for: prayer)
                                    error = nil
                                } catch { self.error = error.localizedDescription }
                            }
                        }
                        if let testTime {
                            Text("Sinov vaqti: \(testTime.formatted(date: .omitted, time: .standard)). Ekranni qulflab kuting.")
                                .font(.footnote)
                        }
                    }.listRowBackground(Palette.card)
                }
                #endif
                if (draft.usesNotifications && notificationsDenied) || (draft.signal == .alarm && alarmsDenied) {
                    Section {
                        if draft.usesNotifications && notificationsDenied {
                            Text("Bildirishnomalarga ruxsat berilmagan.")
                        }
                        if draft.signal == .alarm && alarmsDenied {
                            Text("Uyg‘otuvchi signalga ruxsat berilmagan.")
                        }
                        Link("iPhone sozlamalarini ochish", destination: URL(string: UIApplication.openSettingsURLString)!)
                    }.listRowBackground(Palette.card)
                }
                if let error { Text(error).foregroundStyle(.red).listRowBackground(Palette.card) }
            }
            .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
            .formHeader("\(prayer.rawValue) sozlamalari")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { FormToolbarButton("Yopish") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { FormToolbarButton("Saqlash") { Task { await commit() } }.bold() }
            }
            .disabled(saving).interactiveDismissDisabled(saving)
            .task(id: scenePhase) {
                if scenePhase == .active { await refreshPermissions() }
            }
        }
    }

    @MainActor private func refreshPermissions() async {
        notificationsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
        if #available(iOS 26, *) { alarmsDenied = AlarmManager.shared.authorizationState == .denied }
    }

    private func preview() {
        guard let url = Bundle.main.url(forResource: "prayer-chime", withExtension: "wav") else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }

    @MainActor private func commit() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            try await PrayerAlerts.authorize(draft, replacing: original)
            try save(draft)
            dismiss()
        } catch {
            await refreshPermissions()
            self.error = error.localizedDescription
        }
    }
}
