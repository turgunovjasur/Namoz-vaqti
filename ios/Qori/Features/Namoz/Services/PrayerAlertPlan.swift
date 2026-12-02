import Foundation

struct PrayerEvent {
    let region: PrayerRegion
    let prayer: Prayer
    let fire: Date
    let preference: PrayerPreference
    let advance: Bool

    var kind: PrayerSignal { advance ? .silent : preference.signal }
    var id: String {
        "namoz.\(region.id).\(prayer.rawValue).\(Int(fire.timeIntervalSince1970)).\(advance ? preference.reminder : 0).\(kind.rawValue)"
    }
    var title: String {
        if advance { return "\(prayer.rawValue)ga \(preference.reminder) daqiqa qoldi" }
        return prayer == .quyosh ? "Quyosh chiqish vaqti" : "\(prayer.rawValue) vaqti"
    }
}

struct PrayerAlertPlan {
    let region: PrayerRegion
    let preferences: PrayerPreferences
    private(set) var events: [PrayerEvent] = []
    private(set) var missingDays: Set<Date> = []
    var incomplete: Bool { !missingDays.isEmpty }

    init(region: PrayerRegion, preferences: PrayerPreferences, now: Date,
         loadMonth: (Date) async throws -> PrayerMonth) async throws {
        self.region = region
        self.preferences = preferences
        var period: String?
        var month: PrayerMonth?
        for shift in 0..<30 {
            try Task.checkCancellation()
            let day = PrayerClock.calendar.date(byAdding: .day, value: shift, to: now)!
            if period != PrayerClock.month(day) {
                period = PrayerClock.month(day)
                month = try? await loadMonth(day)
                try Task.checkCancellation()
            }
            guard let schedule = try? month?.day(day) else {
                missingDays.insert(PrayerClock.calendar.startOfDay(for: day))
                continue
            }
            for prayer in Prayer.allCases {
                let pref = preferences[prayer]
                let target = schedule.instant(prayer, on: day, offset: pref.offset)
                if pref.signal != .off && target > now {
                    events.append(.init(region: region, prayer: prayer, fire: target, preference: pref, advance: false))
                }
                let early = target.addingTimeInterval(Double(-pref.reminder * 60))
                if pref.reminder > 0 && early > now {
                    events.append(.init(region: region, prayer: prayer, fire: early, preference: pref, advance: true))
                }
            }
        }
        events.sort { $0.fire == $1.fire ? $0.id < $1.id : $0.fire < $1.fire }
    }

    /// Preserve an installed event only when its source day could not be refreshed.
    /// Reverse its configured offset and lead time in case it fires across midnight.
    func shouldPreserve(fire: Date, matches: (PrayerEvent) -> Bool) -> Bool {
        guard incomplete else { return false }
        for prayer in Prayer.allCases {
            let pref = preferences[prayer]
            for advance in [false, true] where advance ? pref.reminder > 0 : pref.signal != .off {
                let source = fire.addingTimeInterval(Double((advance ? pref.reminder : 0) - pref.offset) * 60)
                if missingDays.contains(PrayerClock.calendar.startOfDay(for: source)),
                   matches(.init(region: region, prayer: prayer, fire: fire, preference: pref, advance: advance)) {
                    return true
                }
            }
        }
        return false
    }

    static func notificationIDs(_ candidates: [String: Date], limit: Int, otherCount: Int) -> Set<String> {
        let capacity = max(0, min(limit, 64 - otherCount))
        let sorted = candidates.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value < $1.value }
        return Set(sorted.prefix(capacity).map(\.key))
    }
}
