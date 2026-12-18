import Foundation

@main struct WidgetChecks {
    static func main() throws {
        let now = ReminderCalendar.date("2026-11-13")!.addingTimeInterval(15 * 3600 + 2 * 60)
        precondition(WidgetCatalog.modules == [.namoz, .hisob, .eslatmalar, .nasihat])
        precondition(WidgetCatalog.modules.reduce(0) { $0 + WidgetCatalog.sizes(for: $1).count } == 12)
        precondition(WidgetCatalog.sizes(for: .hisob) == [.small, .medium, .large])
        precondition(WidgetCatalog.sizes(for: .qori).isEmpty)
        precondition(WidgetCatalog.kind(for: .namoz) == "QoriNextPrayer")
        precondition(Set(WidgetCatalog.modules.map { WidgetCatalog.kind(for: $0) }).count == 4)
        for (seconds, expected) in [(243 * 60, "4 soat 3 daqiqa"), (3600, "1 soat"),
                                    (3599, "1 soat"), (3540, "59 daqiqa"), (1, "1 daqiqa"),
                                    (0, "0 daqiqa"), (-1, "0 daqiqa")] {
            let actual = WidgetCountdown.label(until: now.addingTimeInterval(Double(seconds)), at: now)
            precondition(actual == expected, "Expected \(expected), got \(actual)")
        }

        var data = DashboardSnapshot()
        data.advice = [
            .init(title: "Future", text: "hidden", due: now.addingTimeInterval(60)),
            .init(title: "Unread", text: "new", due: now.addingTimeInterval(-60)),
            .init(title: "Read", text: "old", due: now.addingTimeInterval(-120), readAt: now)
        ]
        precondition(data.unreadAdviceCount(at: now) == 1)
        precondition(data.unreadAdviceCount(at: now.addingTimeInterval(60)) == 2)
        precondition(data.deliveredAdvice(at: now).map(\.title) == ["Unread", "Read"])
        let history: [DashboardSnapshot.Advice] = (1...3).map {
            .init(title: "Read \($0)", text: "history", due: now.addingTimeInterval(Double(-$0 * 60)), readAt: now)
        }
        let queued: [DashboardSnapshot.Advice] = (1...3).map {
            .init(title: "Future \($0)", text: "queue", due: now.addingTimeInterval(Double($0 * 60)))
        }
        data.advice = DashboardSnapshot.widgetAdvice(queued + history, at: now)
        precondition(data.deliveredAdvice(at: now).map(\.title) == ["Read 1", "Read 2", "Read 3"], "Queued future items must not evict delivered history")
        precondition(data.unreadAdviceCount(at: now) == 0)
        precondition(data.unreadAdviceCount(at: now.addingTimeInterval(180)) == 3)
        data.reminders = [
            .init(id: "future", title: "Future", note: "", due: now.addingTimeInterval(1)),
            .init(id: "old", title: "Old", note: "note", due: now.addingTimeInterval(-120)),
            .init(id: "latest", title: "Latest", note: "note", due: now)
        ]
        precondition(data.elapsedReminders(at: now).map(\.id) == ["latest", "old"])

        let legacy = Data(#"{"finance":{"balance":"999999","income":"1","expense":"2","month":"2026-11"},"surahCount":5,"advice":[],"date":0}"#.utf8)
        let migrated = try JSONDecoder().decode(DashboardSnapshot.self, from: legacy)
        precondition(migrated.reminders.isEmpty)
        precondition(!migrated.voiceRecordOnly && migrated.recentVoiceDrafts.isEmpty)
        let encoded = String(decoding: try JSONEncoder().encode(migrated), as: UTF8.self)
        precondition(!encoded.contains("999999") && !encoded.contains("finance") && !encoded.contains("surahCount"))

        // A past weekly event remains available even after midnight; future data is stored
        // for provider transitions but filtered at presentation time.
        var weekly = PersonalReminder(title: "Weekly", startDate: ReminderCalendar.adding(-30, to: now))
        weekly.repeatRule = .weekdays
        weekly.weekdays = [2]
        weekly.hour = 10
        var old = PersonalReminder(title: "Old once", startDate: ReminderCalendar.adding(-90, to: now))
        old.hour = 8
        var future = PersonalReminder(title: "Future", startDate: ReminderCalendar.start(now))
        future.hour = 18
        var state = ReminderState()
        state.items = [weekly, old, future]
        let events = ReminderSchedule.plan(state: state, now: now).widget
        let past = events.filter { $0.due <= now }.sorted { $0.due > $1.due }
        precondition(past.first?.reminder.title == "Weekly")
        precondition(events.contains { $0.reminder.title == "Old once" })
        precondition(events.contains { $0.reminder.title == "Future" && $0.due > now })
        state.items = []
        precondition(ReminderSchedule.plan(state: state, now: now).widget.isEmpty)
        print("PASS: 12 widget sizes, privacy migration, unread/due boundaries, minute countdown, past/recurring reminders")
    }
}
