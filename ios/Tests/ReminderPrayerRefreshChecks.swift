import Foundation
import Combine

@main struct ReminderPrayerRefreshChecks {
    @MainActor static func main() async throws {
        let now = ReminderCalendar.date("2026-11-13")!.addingTimeInterval(8 * 3600)
        func month(_ bomdod: String) throws -> PrayerMonth {
            let data = try JSONSerialization.data(withJSONObject: [
                "meta": ["region": ["slug": "toshkent"], "ym": "2026-11"],
                "period_table": [["date": "13.11.2026", "times": ["bomdod": bomdod,
                    "quyosh": "07:00", "peshin": "12:00", "asr": "15:00", "shom": "17:00", "xufton": "19:00"]]]
            ])
            return try JSONDecoder().decode(PrayerMonth.self, from: data)
        }
        var fixture = try month("05:45")
        let store = ReminderPrayerTimes(readMonth: { _, _ in fixture }, loadMonth: { _, _ in fixture })
        let region = PrayerRegion(id: "Toshkent", name: "Toshkent", slug: "toshkent")
        var item = PersonalReminder(title: "Namoz", startDate: now); item.timeKind = .prayer
        await store.refresh(region: region, data: Data(), items: [item], now: now)
        let before = store.revision
        var publications = 0
        let observation = store.objectWillChange.sink { publications += 1 }
        await store.refresh(region: region, data: Data(), items: [item], now: now)
        precondition(store.revision == before && publications == 0,
                     "Unchanged cached/online schedules must not redraw dependent screens")
        precondition(store.time("Bomdod", on: now) == ReminderCalendar.start(now).addingTimeInterval(5 * 3600 + 45 * 60))
        fixture = try month("05:50")
        await store.refresh(region: region, data: Data(), items: [item], now: now)
        precondition(store.revision > before && store.time("Bomdod", on: now) == ReminderCalendar.start(now).addingTimeInterval(5 * 3600 + 50 * 60),
                     "A changed timetable must still propagate")
        let changed = store.revision
        var preferences = PrayerPreferences(data: Data()); preferences[.bomdod].offset = 10
        await store.refresh(region: region, data: try preferences.encoded(), items: [item], now: now)
        precondition(store.revision > changed && store.time("Bomdod", on: now) == ReminderCalendar.start(now).addingTimeInterval(6 * 3600))
        await store.refresh(region: nil, data: Data(), items: [], now: now)
        precondition(store.time("Bomdod", on: now) == nil, "Removing the region must clear old times")
        let empty = store.revision
        publications = 0
        await store.refresh(region: nil, data: Data(), items: [], now: now)
        precondition(store.revision == empty && publications == 0, "Empty fixed-time reminders require no prayer redraws")
        observation.cancel()
        print("PASS: unchanged prayer schedules publish nothing; timetable/offset/region changes propagate")
    }
}
