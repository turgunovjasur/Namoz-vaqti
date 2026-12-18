import Foundation

enum ReminderCalendar {
    static let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Tashkent")!
        return value
    }()
    static func start(_ date: Date) -> Date { calendar.startOfDay(for: date) }
    static func adding(_ days: Int, to date: Date) -> Date { calendar.date(byAdding: .day, value: days, to: date)! }
    static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func date(_ key: String) -> Date? {
        let f = DateFormatter(); f.calendar = calendar; f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
        guard let date = f.date(from: key), self.key(date) == key else { return nil }
        return date
    }
    static func time(_ date: Date) -> String {
        String(format: "%02d:%02d", calendar.component(.hour, from: date), calendar.component(.minute, from: date))
    }
    static func label(_ date: Date, now: Date = Date()) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Bugun" }
        if calendar.isDate(date, inSameDayAs: adding(1, to: now)) { return "Ertaga" }
        return dayAndMonth(date)
    }
    static func dayAndMonth(_ date: Date) -> String {
        let months = ["yanvar", "fevral", "mart", "aprel", "may", "iyun", "iyul", "avgust", "sentabr", "oktabr", "noyabr", "dekabr"]
        return "\(calendar.component(.day, from: date))-\(months[calendar.component(.month, from: date) - 1])"
    }
    static let selectableDays = date("2000-01-01")!...date("2100-12-31")!
    static func fullDateLabel(_ date: Date) -> String {
        "\(dayAndMonth(date)) \(calendar.component(.year, from: date))"
    }
    static let weekdays: [(Int, String)] = [(2, "Du"), (3, "Se"), (4, "Ch"), (5, "Pa"), (6, "Ju"), (7, "Sh"), (1, "Ya")]
}

enum ReminderRepeat: String, Codable, CaseIterable {
    case once, dates, daily, weekly, weekdays
    var title: String {
        switch self {
        case .once: return "Bir marta"
        case .dates: return "Ko‘p marta"
        case .daily: return "Har kuni"
        case .weekly: return "Har hafta"
        case .weekdays: return "Hafta kunlari"
        }
    }
}
enum ReminderTimeKind: String, Codable, CaseIterable { case fixed, prayer }

struct PersonalReminder: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var note = ""
    var startDate: Date
    var hour = 9
    var minute = 0
    var timeKind = ReminderTimeKind.fixed
    var prayer = "Shom"
    var offsetMinutes = 20
    var repeatRule = ReminderRepeat.once
    var weekdays: Set<Int> = []
    // Optional so previously saved reminders decode without a migration rewrite.
    var selectedDates: Set<String>? = nil
    var snoozes: [String: Date] = [:]

    static let titleLimit = 120
    static let noteLimit = 1000

    var hasValidText: Bool {
        (1...Self.titleLimit).contains(title.trimmingCharacters(in: .whitespacesAndNewlines).count)
            && note.count <= Self.noteLimit
    }

    func hasElapsedOnce(at now: Date, prayerTime: ReminderSchedule.PrayerResolver = { _, _ in nil }) -> Bool {
        guard repeatRule == .once,
              let time = due(on: startDate, dayKey: ReminderCalendar.key(startDate), prayerTime: prayerTime) else { return false }
        return time <= now
    }

    static func newDraft(now: Date = Date()) -> PersonalReminder {
        let today = ReminderCalendar.start(now)
        let latestToday = ReminderCalendar.adding(1, to: today).addingTimeInterval(-60)
        let suggested = min(now.addingTimeInterval(3600), latestToday)
        var item = PersonalReminder(title: "", startDate: today)
        item.hour = ReminderCalendar.calendar.component(.hour, from: suggested)
        item.minute = ReminderCalendar.calendar.component(.minute, from: suggested)
        return item
    }

    /// A new recurrence starts today; choosing an existing recurrence is a no-op.
    mutating func selectSchedule(_ rule: ReminderRepeat, now: Date = Date()) {
        if rule == repeatRule && rule != .once { return }
        if rule == .dates {
            selectedDates = [ReminderCalendar.key(startDate)]
        } else {
            startDate = ReminderCalendar.start(now)
            selectedDates = nil
            if rule == .weekdays && weekdays.isEmpty {
                weekdays = [ReminderCalendar.calendar.component(.weekday, from: now)]
            }
        }
        repeatRule = rule
    }

    func whenTitle(now: Date = Date()) -> String {
        switch repeatRule {
        case .once:
            let label = ReminderCalendar.label(startDate, now: now)
            let year = ReminderCalendar.calendar.component(.year, from: startDate)
            return year == ReminderCalendar.calendar.component(.year, from: now) ? label : "\(label) \(year)"
        case .dates: return "\(selectedDates?.count ?? 0) ta sana"
        case .daily: return repeatRule.title
        case .weekly, .weekdays:
            let days = whenWeekdays
            if days.count == 7 { return "Har kuni" }
            if let day = days.first, days.count == 1 {
                let names = ["yakshanba", "dushanba", "seshanba", "chorshanba", "payshanba", "juma", "shanba"]
                return "Har " + names[day.0 - 1]
            }
            return "Haftada \(days.count) kun"
        }
    }

    func whenSubtitle(now: Date = Date()) -> String {
        let calendar = ReminderCalendar.calendar
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "uz_Latn_UZ")
        formatter.calendar = calendar; formatter.timeZone = calendar.timeZone
        switch repeatRule {
        case .once:
            formatter.dateFormat = "d-MMMM"
            return formatter.string(from: startDate) + " · Bir marta"
        case .daily:
            return calendar.isDate(startDate, inSameDayAs: now) ? "Bugundan boshlab" :
                ReminderCalendar.key(startDate) + " dan boshlab"
        case .weekly, .weekdays:
            let days = whenWeekdays
            return days.map(\.1).joined(separator: ", ") + (days.count == 1 ? " kuni" : " kunlari")
        case .dates:
            let dates = (selectedDates ?? []).sorted().compactMap(ReminderCalendar.date)
            let groups = Dictionary(grouping: dates) { String(ReminderCalendar.key($0).prefix(7)) }
            let currentYear = calendar.component(.year, from: now)
            let showYear = dates.contains { calendar.component(.year, from: $0) != currentYear }
            formatter.dateFormat = showYear ? "MMMM yyyy" : "MMMM"
            return groups.keys.sorted().compactMap { key -> String? in
                guard let days = groups[key], let first = days.first else { return nil }
                return days.map { String(calendar.component(.day, from: $0)) }.joined(separator: ", ") +
                    "-" + formatter.string(from: first)
            }.joined(separator: ", ")
        }
    }

    private var whenWeekdays: [(Int, String)] {
        let selected = repeatRule == .weekly ? [ReminderCalendar.calendar.component(.weekday, from: startDate)] : weekdays
        return ReminderCalendar.weekdays.filter { selected.contains($0.0) }
    }

    func due(on day: Date, dayKey: String, prayerTime: ReminderSchedule.PrayerResolver) -> Date? {
        if let snoozed = snoozes[dayKey] { return snoozed }
        if timeKind == .prayer {
            return prayerTime(prayer, day)?.addingTimeInterval(Double(offsetMinutes * 60))
        }
        return ReminderCalendar.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    var timingLabel: String {
        guard timeKind == .prayer else { return String(format: "%02d:%02d", hour, minute) }
        if offsetMinutes == 0 { return prayer + " vaqtida" }
        return "\(prayer)dan \(abs(offsetMinutes)) daqiqa \(offsetMinutes < 0 ? "oldin" : "keyin")"
    }
    var repeatLabel: String {
        if repeatRule == .dates { return "Ko‘p marta · \(selectedDates?.count ?? 0) kun" }
        return repeatRule == .weekdays ? ReminderCalendar.weekdays.filter { weekdays.contains($0.0) }.map(\.1).joined(separator: ", ") : repeatRule.title
    }
    func occurs(on day: Date) -> Bool {
        if repeatRule == .dates { return selectedDates?.contains(ReminderCalendar.key(day)) == true }
        guard ReminderCalendar.start(day) >= ReminderCalendar.start(startDate) else { return false }
        switch repeatRule {
        case .once: return ReminderCalendar.calendar.isDate(day, inSameDayAs: startDate)
        case .dates: return false // Explicit dates are handled before the start-date guard.
        case .daily: return true
        case .weekly: return ReminderCalendar.calendar.component(.weekday, from: day) == ReminderCalendar.calendar.component(.weekday, from: startDate)
        case .weekdays: return weekdays.contains(ReminderCalendar.calendar.component(.weekday, from: day))
        }
    }
}

struct ReminderOccurrence: Identifiable, Equatable {
    let reminder: PersonalReminder
    let day: Date
    let due: Date
    let id: String

    init(reminder: PersonalReminder, day: Date, due: Date, dayKey: String? = nil) {
        self.reminder = reminder
        self.day = day
        self.due = due
        id = reminder.id.uuidString + "." + (dayKey ?? ReminderCalendar.key(day))
    }
    var isSnoozed: Bool { reminder.snoozes[ReminderCalendar.key(day)] != nil }
}
struct ReminderCompletion: Codable, Equatable, Identifiable {
    let id: String
    let reminderID: UUID
    let title: String
    let due: Date
    let completedAt: Date
}
struct ChecklistProduct: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var isChecked = false
}

struct ReminderChecklist: Identifiable, Codable, Equatable {
    // When enabled, the corresponding PersonalReminder uses this same identifier.
    var id = UUID()
    var name = ""
    var products: [ChecklistProduct] = []

    var progress: String {
        "\(products.filter(\.isChecked).count)/\(products.count) olindi"
    }
}

struct ReminderState: Codable, Equatable {
    var version = 1
    var items: [PersonalReminder] = []
    var history: [ReminderCompletion] = []
    var notificationsEnabled = true
    var soundEnabled = true
    var lists: [ReminderChecklist] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        items = try c.decode([PersonalReminder].self, forKey: .items)
        history = try c.decode([ReminderCompletion].self, forKey: .history)
        notificationsEnabled = try c.decode(Bool.self, forKey: .notificationsEnabled)
        soundEnabled = try c.decode(Bool.self, forKey: .soundEnabled)
        lists = try c.decodeIfPresent([ReminderChecklist].self, forKey: .lists) ?? []
    }

    func checklist(_ id: UUID) -> ReminderChecklist? {
        lists.first { $0.id == id }
    }
}

// Compare the actual inputs: JSON object-key order can change between encodes,
// which would cancel and restart SwiftUI's refresh task on unrelated redraws.
struct ReminderRefreshKey: Equatable {
    var active: Bool
    var enabled: Bool
    var regionID: String
    var preferences: Data
    var items: [PersonalReminder]
    var browsingDay: String?
    var clockRevision = 0
}

struct ReminderListRefreshKey: Equatable {
    var active: Bool
    var browsingDate: Date?
    var items: [PersonalReminder]
    var prayerRevision: Int
}

struct ReminderDaySchedule {
    let events: [ReminderOccurrence]
    let unresolved: [PersonalReminder]

    func nextDisplayUpdate(after now: Date, showsCountdown: Bool = true) -> Date {
        let minute = ReminderCalendar.calendar.dateInterval(of: .minute, for: now)!.end
        guard let due = events.lazy.map(\.due).filter({ $0 > now }).min() else { return minute }
        // Most events fall on whole minutes. Legacy snoozes can retain seconds,
        // so preserve their exact due time and the nearest reminder's countdown.
        guard showsCountdown else { return min(minute, due) }
        let remaining = due.timeIntervalSince(now)
        let countdown = due.addingTimeInterval(-max(0, ceil(remaining / 60) - 1) * 60)
        return min(minute, countdown)
    }

    func upcoming(at now: Date) -> [ReminderOccurrence] { events.filter { $0.due > now } }
    func elapsed(at now: Date) -> [ReminderOccurrence] {
        events.filter { $0.due <= now }.sorted { $0.due == $1.due ? $0.id < $1.id : $0.due > $1.due }
    }
}

enum ReminderSchedule {
    typealias PrayerResolver = (String, Date) -> Date?
    static func nextMaintenance(after now: Date, events: [ReminderOccurrence],
                                hasPrayerReminders: Bool, missingPrayerTimes: Bool) -> Date {
        var next = ReminderCalendar.adding(1, to: ReminderCalendar.start(now))
        if let due = events.lazy.map(\.due).filter({ $0 > now }).min() { next = min(next, due) }
        if hasPrayerReminders {
            next = min(next, now.addingTimeInterval(missingPrayerTimes ? 60 : 3600))
        }
        return next
    }
    /// Calendar display is independent of completion history and the notification horizon.
    static func day(state: ReminderState, on date: Date,
                    prayerTime: PrayerResolver = { _, _ in nil }) -> ReminderDaySchedule {
        let start = ReminderCalendar.start(date)
        let end = ReminderCalendar.adding(1, to: start)
        var events: [ReminderOccurrence] = []
        var unresolved: [PersonalReminder] = []
        var unresolvedIDs = Set<UUID>()
        for item in state.items {
            // Prayer offsets can bring either adjacent day's occurrence into this day.
            var candidates = Set((-1...1).map { ReminderCalendar.adding($0, to: start) }.filter { item.occurs(on: $0) })
            candidates.formUnion(item.snoozes.keys.compactMap(ReminderCalendar.date))
            for day in candidates {
                let key = ReminderCalendar.key(day)
                guard let due = item.due(on: day, dayKey: key, prayerTime: prayerTime) else {
                    let mayFallOnDate = day == start ||
                        (day < start && item.offsetMinutes > 0) || (day > start && item.offsetMinutes < 0)
                    if mayFallOnDate && unresolvedIDs.insert(item.id).inserted { unresolved.append(item) }
                    continue
                }
                if due >= start && due < end { events.append(.init(reminder: item, day: day, due: due)) }
            }
        }
        return .init(events: events.sorted { $0.due == $1.due ? $0.id < $1.id : $0.due < $1.due },
                     unresolved: unresolved.sorted { $0.title < $1.title })
    }

    static func notificationCapacity(otherCount: Int, unknownCount: Int) -> Int {
        max(0, min(20 - unknownCount, 64 - otherCount))
    }
    static func candidateDays(item: PersonalReminder, now: Date, days: Int) -> Set<Date> {
        var candidates = Set(item.snoozes.keys.compactMap(ReminderCalendar.date))
        if item.repeatRule == .once { candidates.insert(ReminderCalendar.start(item.startDate)) }
        else if item.repeatRule == .dates { candidates.formUnion((item.selectedDates ?? []).compactMap(ReminderCalendar.date)) }
        else {
            let anchor = max(ReminderCalendar.start(now), ReminderCalendar.start(item.startDate))
            for shift in -1..<max(1, days) {
                let day = ReminderCalendar.adding(shift, to: anchor)
                if item.occurs(on: day) { candidates.insert(day) }
            }
        }
        return candidates
    }
    static func prayerMonths(items: [PersonalReminder], now: Date, days: Int = 60) -> [Date] {
        var months: [String: Date] = [:]
        for item in items where item.timeKind == .prayer {
            for day in candidateDays(item: item, now: now, days: days) {
                months[String(ReminderCalendar.key(day).prefix(7))] = day
            }
        }
        return months.sorted { $0.key < $1.key }.map(\.value)
    }
    struct Plan {
        var notifications: [ReminderOccurrence] = []
        var widget: [ReminderOccurrence] = []
    }

    /// Resolve each occurrence once. The widget includes recent history, while
    /// notifications respect completed items and the shorter scheduling window.
    static func plan(state: ReminderState, now: Date, days: Int = 60,
                     prayerTime: PrayerResolver = { _, _ in nil }) -> Plan {
        let today = ReminderCalendar.start(now)
        let yesterday = ReminderCalendar.adding(-1, to: today)
        let lookback = ReminderCalendar.adding(-14, to: today)
        let completed = Set(state.history.map(\.id))
        var dayKeys: [Date: String] = [:]
        var candidates: [(event: ReminderOccurrence, notify: Bool)] = []
        for item in state.items {
            if Task.isCancelled { return Plan() }
            let anchor = max(today, ReminderCalendar.start(item.startDate))
            let end = ReminderCalendar.adding(max(1, days), to: anchor)
            for day in candidateDays(item: item, now: lookback, days: max(1, days) + 15) {
                let key = dayKeys[day, default: ReminderCalendar.key(day)]
                dayKeys[day] = key
                guard let due = item.due(on: day, dayKey: key, prayerTime: prayerTime) else { continue }
                let event = ReminderOccurrence(reminder: item, day: day, due: due, dayKey: key)
                let explicit = item.repeatRule == .once || item.repeatRule == .dates || item.snoozes[key] != nil
                let inWindow = day >= yesterday && day < end && (day >= today || due >= today)
                candidates.append((event, (explicit || inWindow) && !completed.contains(event.id)))
            }
        }
        candidates.sort {
            $0.event.due == $1.event.due ? $0.event.id < $1.event.id : $0.event.due < $1.event.due
        }
        let firstFuture = candidates.firstIndex { $0.event.due > now } ?? candidates.endIndex
        let widgetRange = max(0, firstFuture - 4)..<min(candidates.count, firstFuture + 512)
        return Plan(notifications: candidates.compactMap { $0.notify ? $0.event : nil },
                    widget: candidates[widgetRange].map(\.event))
    }

}

enum ReminderError: LocalizedError {
    case invalid, unavailable, missing
    var errorDescription: String? {
        switch self {
        case .invalid: return "Nom, sana, vaqt va takrorlash kunlarini tekshiring."
        case .unavailable: return "Eslatmalar faylini ochib bo‘lmadi. Mavjud ma’lumotlar saqlab qolindi."
        case .missing: return "Bu eslatma endi mavjud emas."
        }
    }
}
