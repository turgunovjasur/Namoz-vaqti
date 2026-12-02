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
        let finance = await provider.timeline()
        precondition(finance.entries.allSatisfy { $0.module == .hisob })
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
