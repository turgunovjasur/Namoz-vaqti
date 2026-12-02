import Foundation
import Combine

struct ReminderPrayerSnapshot {
    let months: [String: PrayerMonth]
    let preferences: PrayerPreferences

    func time(_ name: String, on date: Date) -> Date? {
        guard let prayer = Prayer(rawValue: name), let day = try? months[PrayerClock.month(date)]?.day(date) else { return nil }
        return day.instant(prayer, on: date, offset: preferences[prayer].offset)
    }

    // The snapshot contains values only. This nonisolated async operation can
    // run on the cooperative executor without accessing UI or mutable stores.
    func plan(for state: ReminderState, at now: Date) async -> ReminderSchedule.Plan {
        var days: [Date: PrayerDay] = [:]
        return ReminderSchedule.plan(state: state, now: now) { name, date in
            guard let prayer = Prayer(rawValue: name) else { return nil }
            if days[date] == nil {
                days[date] = try? months[PrayerClock.month(date)]?.day(date)
            }
            return days[date]?.instant(prayer, on: date, offset: preferences[prayer].offset)
        }
    }
}

@MainActor
final class ReminderPrayerTimes: ObservableObject {
    @Published var browsingDay: Date?
    @Published private(set) var revision = 0
    @Published private(set) var issue: String?
    private var months: [String: PrayerMonth] = [:]
    private var regionID = ""
    private var preferences = PrayerPreferences(data: Data())
    private let readMonth: (String, Date) -> PrayerMonth?
    private let loadMonth: (String, Date) async throws -> PrayerMonth

    init(readMonth: @escaping (String, Date) -> PrayerMonth? = { PrayerMonth.cached(slug: $0, date: $1, requiringDay: false) },
         loadMonth: @escaping (String, Date) async throws -> PrayerMonth = {
             try await PrayerMonth.load(slug: $0, date: $1, requiringDay: false)
         }) {
        self.readMonth = readMonth
        self.loadMonth = loadMonth
    }

    func snapshot(region: String, settings: Data) -> ReminderPrayerSnapshot {
        .init(months: regionID == region ? months : [:], preferences: PrayerPreferences(data: settings))
    }

    func time(_ name: String, on day: Date) -> Date? {
        guard let prayer = Prayer(rawValue: name), let schedule = try? months[PrayerClock.month(day)]?.day(day) else { return nil }
        return schedule.instant(prayer, on: day, offset: preferences[prayer].offset)
    }
    func refresh(region: PrayerRegion?, data: Data, items: [PersonalReminder], now: Date = Date()) async {
        guard !Task.isCancelled else { return }
        let updatedPreferences = PrayerPreferences(data: data)
        let offsetsChanged = Prayer.allCases.contains { preferences[$0].offset != updatedPreferences[$0].offset }
        let updatedRegion = region?.id ?? ""
        let regionChanged = regionID != updatedRegion
        preferences = updatedPreferences
        if regionChanged { months = [:]; regionID = updatedRegion }
        if offsetsChanged || regionChanged { revision += 1 }
        guard items.contains(where: { $0.timeKind == .prayer }), let region else {
            if issue != nil { issue = nil }
            return
        }
        var dates = ReminderSchedule.prayerMonths(items: items, now: ReminderCalendar.adding(-14, to: now), days: 75)
        if let browsingDay {
            for offset in -1...1 {
                let day = ReminderCalendar.adding(offset, to: browsingDay)
                if !dates.contains(where: { PrayerClock.month($0) == PrayerClock.month(day) }) { dates.append(day) }
            }
        }
        var cacheChanged = false
        for date in dates {
            if let value = readMonth(region.slug, date), months[PrayerClock.month(date)] != value {
                months[PrayerClock.month(date)] = value
                cacheChanged = true
            }
        }
        if cacheChanged { revision += 1 }
        var failed = false
        for date in dates {
            guard !Task.isCancelled else { return }
            do {
                let value = try await loadMonth(region.slug, date)
                try Task.checkCancellation()
                if months[PrayerClock.month(date)] != value {
                    months[PrayerClock.month(date)] = value
                    revision += 1
                }
            } catch {
                if Task.isCancelled { return }
                if months[PrayerClock.month(date)] == nil { failed = true }
            }
        }
        let updatedIssue = failed ? "Ayrim sanalar uchun namoz jadvali yuklanmagan. Internetga ulanib qayta oching." : nil
        if issue != updatedIssue { issue = updatedIssue }
    }
}
