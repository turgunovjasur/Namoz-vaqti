import Foundation
import SwiftUI
import WidgetKit

@main struct DashboardProviderChecks {
    static func main() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SharedDashboardStore(directory: directory)
        var menus = MenuPreferences()
        let now = PrayerClock.calendar.startOfDay(for: Date()).addingTimeInterval(14 * 3600)
        try store.savePreferences(menus)
        try store.select(.qori)
        let settings = WidgetSettings(region: PrayerRegion(id: "test", name: "Test", slug: "test"), preferences: PrayerPreferences(data: Data()))
        var reads = 0
        var provider = Provider(module: .namoz, store: store, now: { now }, readSettings: { settings }, readMonth: { _, _ in reads += 1; return nil })
        let prayer = await provider.timeline()
        precondition(prayer.entries.allSatisfy { $0.module == .namoz }, "Fixed widgets ignore legacy shared cursor")
        precondition(reads > 0)
        menus.setEnabled(.namoz, false)
        try store.savePreferences(menus)
        provider.readSettings = { fatalError("Disabled prayer must not read settings") }
        provider.readMonth = { _, _ in fatalError("Disabled prayer must not load schedules") }
        let disabled = await provider.timeline()
        precondition(disabled.entries.allSatisfy { !$0.enabled.contains(.namoz) && $0.prayer.rows.isEmpty })
        var snapshot = DashboardSnapshot()
        let due = now.addingTimeInterval(600)
        snapshot.reminders = [.init(id: "reminder", title: "Later", note: "Note", due: due)]
        snapshot.advice = [.init(title: "Advice", text: "Text", due: due)]
        try store.saveSnapshot(snapshot)
        provider = Provider(module: .eslatmalar, store: store, now: { now }, readSettings: { fatalError("Reminder widget must not read prayer settings") })
        let reminder = await provider.timeline()
        precondition(reminder.entries.first!.dashboard.elapsedReminders(at: now).isEmpty)
        precondition(reminder.entries.contains { $0.date == due && $0.dashboard.elapsedReminders(at: $0.date).count == 1 })
        provider.module = .nasihat
        let advice = await provider.timeline()
        precondition(advice.entries.first!.dashboard.unreadAdviceCount(at: now) == 0)
        precondition(advice.entries.contains { $0.date == due && $0.dashboard.unreadAdviceCount(at: $0.date) == 1 })
        provider.module = .hisob
        let beforeOptIn = await provider.timeline()
        precondition(beforeOptIn.entries.allSatisfy { !$0.dashboard.voiceEnabled })
        try store.updateSnapshot { $0.voiceEnabled = true }
        let finance = await provider.timeline()
        precondition(finance.entries.allSatisfy { $0.dashboard.voiceEnabled })
        precondition(finance.entries.allSatisfy { $0.module == .hisob })
        let draftID = UUID()
        try store.updateSnapshot { $0.voiceState = .recording(draftID, started: now) }
        let recording = await provider.timeline()
        precondition(recording.entries.first?.dashboard.voiceState == .recording(draftID, started: now))
        precondition(recording.entries.contains {
            $0.date == now.addingTimeInterval(LedgerWidgetVoiceState.recordingLimit) &&
            $0.dashboard.voiceState == .saved(draftID, analyzing: false)
        })
        let earlier = UUID(), previous = UUID()
        try store.updateSnapshot {
            $0.voiceRecordOnly = true
            $0.recentVoiceDrafts = [.init(id: previous, createdAt: now.addingTimeInterval(-60)),
                                    .init(id: earlier, createdAt: now.addingTimeInterval(-120))]
        }
        for state: LedgerWidgetVoiceState in [.saved(draftID, analyzing: true), .ready(draftID),
                                               .audioOnly(draftID), .analysisFailed(draftID), .startFailed] {
            try store.updateSnapshot { $0.voiceState = state }
            let result = await provider.timeline()
            precondition(result.entries.allSatisfy { $0.dashboard.voiceState == state })
            precondition(result.entries.allSatisfy { $0.dashboard.recentVoiceDrafts.map(\.id) == [previous, earlier] })
            precondition(state == .startFailed ? state.draftID == nil : state.draftID == draftID)
        }
        let until = now.addingTimeInterval(1)
        try store.updateSnapshot {
            $0.voiceState = .audioOnly(draftID)
            $0.voiceConfirmationUntil = until
            $0.voiceConfirmationDraftID = draftID
            $0.recentVoiceDrafts.insert(.init(id: draftID, createdAt: now), at: 0)
        }
        let stopped = await provider.timeline()
        precondition(stopped.entries.first?.dashboard.voiceConfirmationUntil == until)
        precondition(stopped.entries.contains { $0.date == until && $0.dashboard.voiceConfirmationUntil == nil })
        precondition(stopped.entries.first!.dashboard.visibleVoiceDrafts(at: now).map(\.id) == [previous, earlier])
        precondition(stopped.entries.allSatisfy { entry in
            let expected = entry.date < until ? [previous, earlier] : [draftID, previous]
            return entry.dashboard.visibleVoiceDrafts(at: entry.date).map(\.id) == expected
        })
        provider.now = { until.addingTimeInterval(2) }
        let late = await provider.timeline()
        precondition(late.entries.allSatisfy { $0.dashboard.voiceConfirmationUntil == nil })
        precondition(WidgetCatalog.voiceDraftID(WidgetCatalog.voiceDraftURL(draftID)) == draftID)
        precondition(WidgetCatalog.voiceDraftID(WidgetCatalog.addEntryURL) == nil)
        if #available(iOS 18, *) {
            let format = WidgetCountdown.format
            let end = WidgetCountdown.roundedEnd(due)
            precondition(format.format(now..<end) == "10 daqiqa")
            precondition(format.format(now.addingTimeInterval(60)..<end) == "9 daqiqa")
            precondition(format.format(due.addingTimeInterval(-1)..<end) == "1 daqiqa")
            precondition(format.format(due..<end) == "0 daqiqa")
            precondition(format.format(due.addingTimeInterval(-243 * 60)..<end) == "4 soat 3 daqiqa")
            let restored = try JSONDecoder().decode(Date.ComponentsFormatStyle.self, from: JSONEncoder().encode(format))
            precondition(restored == format)
        }
        print("PASS: fixed-module provider, disabled zero reads, reminder/advice due transitions, live minute format")
    }
}
