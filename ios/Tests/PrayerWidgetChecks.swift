import Foundation

@main struct PrayerWidgetChecks {
    static func main() async throws {
        let day = try PrayerDay(["bomdod":"05:45", "quyosh":"07:06", "peshin":"12:07", "asr":"15:26", "shom":"17:12", "xufton":"18:29"])
        let base = PrayerClock.calendar.date(from: DateComponents(year: 2026, month: 11, day: 11))!
        let tomorrow = PrayerClock.tomorrow(base)
        let rows = PrayerWidgetSnapshot.rows(day: day, date: base, offsets: ["Asr": 10])
            + PrayerWidgetSnapshot.rows(day: day, date: tomorrow, offsets: ["Asr": 10])
        let at = base.addingTimeInterval(14 * 3600)
        let snapshot = PrayerWidgetSnapshot(date: at, region: "Sinov", rows: rows)
        precondition(snapshot.upcoming.map(\.prayer) == [.asr, .shom, .xufton])
        precondition(PrayerClock.time(snapshot.upcoming[0].time) == "15:36")
        precondition(snapshot.today.count == 6 && snapshot.today[1].prayer == .quyosh)
        let morning = PrayerWidgetSnapshot(date: base.addingTimeInterval(6 * 3600), region: "Sinov", rows: rows)
        precondition(morning.upcoming.first?.prayer == .peshin, "Sunrise is in daily schedule but not next-prayer selection")
        let night = PrayerWidgetSnapshot(date: base.addingTimeInterval(23 * 3600), region: "Sinov", rows: rows)
        precondition(night.upcoming.first?.prayer == .bomdod)
        precondition(night.today.allSatisfy { PrayerClock.calendar.isDate($0.day, inSameDayAs: base) })
        let midnight = PrayerWidgetSnapshot(date: tomorrow, region: "Sinov", rows: rows)
        precondition(midnight.today.allSatisfy { PrayerClock.calendar.isDate($0.day, inSameDayAs: tomorrow) })
        precondition(PrayerWidgetSnapshot(date: at, region: "", rows: []).upcoming.isEmpty)
        let loadedKey = "old-region" + PrayerClock.day(base)
        let wrongRegion = PrayerWidgetSnapshot.loaded(date: at, region: "New", slug: "new-region", loadedKey: loadedKey,
                                                     today: day, tomorrow: day, offsets: [:])
        precondition(wrongRegion.rows.isEmpty, "Old region schedule must not be relabeled as new region")
        let wrongDay = PrayerWidgetSnapshot.loaded(date: tomorrow, region: "Old", slug: "old-region", loadedKey: loadedKey,
                                                  today: day, tomorrow: day, offsets: [:])
        precondition(wrongDay.rows.isEmpty, "Yesterday's schedule must not be relabeled as today")
        let valid = PrayerWidgetSnapshot.loaded(date: at, region: "Old", slug: "old-region", loadedKey: loadedKey,
                                               today: day, tomorrow: day, offsets: [:])
        precondition(valid.today.count == 6 && valid.upcoming.count == 3)
        var alerts = PrayerPreferences(data: Data())
        alerts[.asr].signal = .alarm
        alerts[.asr].reminder = 10
        let start = PrayerClock.calendar.date(from: DateComponents(year: 2026, month: 12, day: 20))!
        var months: [String] = []
        let region = PrayerRegion(id: "town", name: "Town", slug: "town")
        let plan = try await PrayerAlertPlan(region: region, preferences: alerts, now: start) { date in
            let period = PrayerClock.month(date)
            months.append(period)
            let entries = (1...31).filter { $0 != 27 }.map { number in
                PrayerMonth.Row(date: String(format: "%02d.%@.%@", number, String(period.suffix(2)), String(period.prefix(4))),
                                times: ["bomdod":"05:45", "quyosh":"07:06", "peshin":"12:07",
                                        "asr":"15:26", "shom":"17:12", "xufton":"18:29"])
            }
            return PrayerMonth(meta: .init(region: .init(slug: "town"), ym: period), period_table: entries)
        }
        precondition(months == ["2026-12", "2027-01"], "Only one lookup per month, also across a year boundary")
        precondition(plan.incomplete && plan.events.count == 58, "Known days after an offline gap still produce alarms and advance reminders")
        let lastAlarm = plan.events.filter { $0.kind == .alarm }.last!.fire
        precondition(PrayerClock.day(lastAlarm) == "18.01.2027" && PrayerClock.time(lastAlarm) == "15:26")
        let messages = plan.events.filter { $0.kind != .alarm }
        let dates = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0.fire) })
        let selected = PrayerAlertPlan.notificationIDs(dates, limit: 40, otherCount: 62)
        precondition(selected == Set(messages.prefix(2).map(\.id)), "Only the two nearest notifications fit beside 62 other requests")
        let gap = PrayerClock.calendar.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 15, minute: 16))!
        let saved = PrayerEvent(region: region, prayer: .asr, fire: gap, preference: alerts[.asr], advance: true)
        precondition(plan.shouldPreserve(fire: gap) { $0.id == saved.id }, "Keep an installed reminder on the missing day")
        let corrected = PrayerEvent(region: region, prayer: .asr, fire: lastAlarm.addingTimeInterval(60),
                                    preference: alerts[.asr], advance: false)
        precondition(!plan.shouldPreserve(fire: corrected.fire) { $0.id == corrected.id },
                     "An old time on a corrected day must not create a duplicate alert")
        print("PASS: widget next-three, sunrise exclusion, offsets, midnight, empty data; 30-day alert horizon, offline gaps, month/year rollover and capacity")
    }
}
