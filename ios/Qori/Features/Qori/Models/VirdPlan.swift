import Combine
import Foundation

enum VirdMode: String, Codable, CaseIterable {
    case xatm, daily
}

struct VirdSettings: Codable, Equatable {
    var start = PersonalReminder(title: "Vird", startDate: ReminderCalendar.start(Date()),
                                 hour: 8, repeatRule: .daily)
    var endMinute = 22 * 60
    var hours = 4
    var notificationsEnabled = true
    var soundEnabled = true
}

struct VirdPlan: Codable, Equatable, Identifiable {
    static let pageCount = 604

    let id: UUID
    private(set) var mode: VirdMode
    let months: Int
    private(set) var pagesPerDay: Int
    let started: Date
    var settings: VirdSettings

    private struct Reading: Codable, Equatable {
        let pages: ClosedRange<Int>
        let day: Int
        // Older records confirmed a whole daily assignment.
        var closesAssignment: Bool? = nil
    }

    // Keep original page boundaries and confirmation days across pace changes.
    private var readings: [Reading] = []
    // A pace edit changes future targets, without rewriting the earlier schedule.
    private struct PaceAnchor: Codable, Equatable {
        let day: Int
        let scheduledPages: Int
    }
    private var paceAnchor: PaceAnchor?

    init(pagesPerDay: Int = 1, started: Date = Date(), settings: VirdSettings = VirdSettings()) {
        self.init(mode: .daily, pagesPerDay: pagesPerDay, started: started, settings: settings)
    }

    init(mode: VirdMode, months: Int = 1, pagesPerDay: Int = 1,
         started: Date = Date(), settings: VirdSettings = VirdSettings()) {
        id = UUID()
        self.mode = mode
        self.months = min(12, max(1, months))
        self.pagesPerDay = min(Self.pageCount, max(1, pagesPerDay))
        self.started = ReminderCalendar.start(started)
        self.settings = settings
    }

    private enum CodingKeys: String, CodingKey {
        case id, mode, months, pagesPerDay, started, settings, readings, paceAnchor
    }
    private enum LegacyKeys: String, CodingKey { case completions }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(UUID.self, forKey: .id)
        mode = try fields.decode(VirdMode.self, forKey: .mode)
        months = try fields.decode(Int.self, forKey: .months)
        pagesPerDay = try fields.decode(Int.self, forKey: .pagesPerDay)
        started = try fields.decode(Date.self, forKey: .started)
        settings = try fields.decode(VirdSettings.self, forKey: .settings)
        paceAnchor = try fields.decodeIfPresent(PaceAnchor.self, forKey: .paceAnchor)
        if let paceAnchor, paceAnchor.day < 0 || !(0...Self.pageCount).contains(paceAnchor.scheduledPages) {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard (1...12).contains(months), (1...Self.pageCount).contains(pagesPerDay),
              ReminderCalendar.start(started) == started else { throw CocoaError(.fileReadCorruptFile) }
        if fields.contains(.readings) {
            readings = try fields.decode([Reading].self, forKey: .readings)
        } else {
            // Previous releases persisted assignment indices tied to the original pace.
            let legacy = try decoder.container(keyedBy: LegacyKeys.self)
            let completed = try legacy.decode([Int: Int].self, forKey: .completions)
            let count = mode == .xatm ? calendarDays : Self.daysToRead(Self.pageCount, at: pagesPerDay)
            var previousDay = -1
            for (index, day) in completed.sorted(by: { $0.key < $1.key }) {
                guard (0..<count).contains(index), day >= index else { throw CocoaError(.fileReadCorruptFile) }
                let pages: ClosedRange<Int>
                if mode == .xatm {
                    pages = monthlyPages(at: index, count: count)
                } else {
                    guard index == readings.count, day > previousDay else { throw CocoaError(.fileReadCorruptFile) }
                    let first = index * pagesPerDay + 1
                    pages = first...min(Self.pageCount, first + pagesPerDay - 1)
                }
                readings.append(Reading(pages: pages, day: day))
                previousDay = day
            }
        }
        guard isValid else { throw CocoaError(.fileReadCorruptFile) }
    }

    static func daysToRead(_ pages: Int, at pace: Int) -> Int {
        guard pages > 0, pace > 0 else { return 0 }
        return 1 + (pages - 1) / pace
    }

    private func dayIndex(_ day: Date) -> Int {
        ReminderCalendar.calendar.dateComponents([.day], from: started, to: ReminderCalendar.start(day)).day!
    }

    private var calendarDays: Int {
        let deadline = ReminderCalendar.calendar.date(byAdding: .month, value: months, to: started)!
        return dayIndex(deadline)
    }

    private func monthlyPages(at index: Int, count: Int) -> ClosedRange<Int> {
        (index * Self.pageCount / count + 1)...((index + 1) * Self.pageCount / count)
    }

    var editablePagesPerDay: Int {
        mode == .xatm ? Self.daysToRead(Self.pageCount, at: calendarDays) : pagesPerDay
    }

    var dailyPageCounts: ClosedRange<Int> {
        if mode == .xatm {
            let count = calendarDays
            return (Self.pageCount / count)...Self.daysToRead(Self.pageCount, at: count)
        }
        let remainder = Self.pageCount % pagesPerDay
        return (remainder == 0 ? pagesPerDay : remainder)...pagesPerDay
    }

    var completedPageCount: Int { readings.reduce(0) { $0 + $1.pages.count } }

    var isComplete: Bool { completedPageCount == Self.pageCount }

    private func scheduledBefore(_ offset: Int) -> Int {
        if mode == .xatm {
            return min(max(0, offset), calendarDays) * Self.pageCount / calendarDays
        }
        let anchor = paceAnchor ?? PaceAnchor(day: 0, scheduledPages: 0)
        let elapsed = min(Self.pageCount, max(0, offset - anchor.day))
        return min(Self.pageCount, anchor.scheduledPages + elapsed * pagesPerDay)
    }

    func dailyShortfall(on day: Date) -> (days: Int, pages: Int) {
        guard mode == .daily else { return (0, 0) }
        let pages = max(0, scheduledBefore(dayIndex(day)) - completedPageCount)
        return (Self.daysToRead(pages, at: pagesPerDay), pages)
    }

    // Readings stay sorted by first page. Earlier calendar plans can leave holes.
    private var unreadRanges: [ClosedRange<Int>] {
        var next = 1
        var ranges: [ClosedRange<Int>] = []
        for reading in readings {
            if next < reading.pages.lowerBound { ranges.append(next...(reading.pages.lowerBound - 1)) }
            next = reading.pages.upperBound + 1
        }
        if next <= Self.pageCount { ranges.append(next...Self.pageCount) }
        return ranges
    }

    func pagesRead(on day: Date) -> Int {
        let offset = dayIndex(day)
        return readings.filter { $0.day == offset }.reduce(0) { $0 + $1.pages.count }
    }

    func readRanges(on day: Date) -> [ClosedRange<Int>] {
        let offset = dayIndex(day)
        var ranges: [ClosedRange<Int>] = []
        for reading in readings where reading.day == offset {
            if let last = ranges.last, last.upperBound + 1 == reading.pages.lowerBound {
                ranges[ranges.count - 1] = last.lowerBound...reading.pages.upperBound
            } else {
                ranges.append(reading.pages)
            }
        }
        return ranges
    }

    func dailyPageCounts(inMonthOf date: Date) -> [Int] {
        let calendar = ReminderCalendar.calendar
        let first = calendar.dateInterval(of: .month, for: date)!.start
        let firstDay = dayIndex(first)
        let dayCount = calendar.range(of: .day, in: .month, for: first)!.count
        var counts = Array(repeating: 0, count: dayCount)
        for reading in readings {
            let index = reading.day - firstDay
            if counts.indices.contains(index) { counts[index] += reading.pages.count }
        }
        return counts
    }

    func additionalPage(on day: Date) -> Int? {
        guard day >= started, pagesRead(on: day) > 0, assignment(on: day) == nil else { return nil }
        return unreadRanges.first?.lowerBound
    }

    func estimatedFinish(on day: Date) -> Date {
        let today = max(started, ReminderCalendar.start(day))
        let due = assignment(on: today)?.count ?? 0
        let daysAfterToday = Self.daysToRead(Self.pageCount - completedPageCount - due, at: pagesPerDay)
        return ReminderCalendar.adding(daysAfterToday, to: today)
    }

    func remainingReadingDays(at pace: Int) -> Int {
        if mode == .xatm, pace == editablePagesPerDay { return outstandingMonthlyPages(before: calendarDays, count: calendarDays).count }
        return unreadRanges.reduce(0) { $0 + Self.daysToRead($1.count, at: pace) }
    }

    func assignment(on day: Date) -> ClosedRange<Int>? {
        let offset = dayIndex(day)
        guard offset >= 0 else { return nil }
        switch mode {
        case .daily:
            guard !readings.contains(where: { $0.day > offset || ($0.day == offset && $0.closesAssignment != false) }),
                  let range = unreadRanges.first else { return nil }
            let remaining = pagesPerDay - pagesRead(on: day)
            guard remaining > 0 else { return nil }
            return range.lowerBound...min(range.upperBound, range.lowerBound + remaining - 1)
        case .xatm:
            let count = calendarDays
            if offset < count {
                let range = monthlyPages(at: offset, count: count)
                return unreadRanges.first { $0.overlaps(range) }?.clamped(to: range)
            }
            guard !readings.contains(where: { $0.day == offset && $0.closesAssignment != false }) else { return nil }
            return outstandingMonthlyPages(before: count, count: count).first?.pages
        }
    }

    private func outstandingMonthlyPages(before end: Int, count: Int) -> [(index: Int, pages: ClosedRange<Int>)] {
        let unread = unreadRanges
        return (0..<end).compactMap { index in
            let range = monthlyPages(at: index, count: count)
            guard let remaining = unread.first(where: { $0.overlaps(range) }) else { return nil }
            return (index, remaining.clamped(to: range))
        }
    }

    func overdue(on day: Date) -> [ClosedRange<Int>] {
        overdueAssignments(on: day).map(\.pages)
    }

    func overdueAssignments(on day: Date) -> [(date: Date, pages: ClosedRange<Int>)] {
        guard mode == .xatm else { return [] }
        let count = calendarDays
        let past = max(0, min(count, dayIndex(day)))
        return outstandingMonthlyPages(before: past, count: count).map {
            (ReminderCalendar.adding($0.index, to: started), $0.pages)
        }
    }

    func finished(on day: Date) -> ClosedRange<Int>? {
        let offset = dayIndex(day)
        guard offset >= 0 else { return nil }
        if mode == .xatm {
            let count = calendarDays
            if offset < count {
                let range = monthlyPages(at: offset, count: count)
                guard !unreadRanges.contains(where: { $0.overlaps(range) }) else { return nil }
                return range
            }
        }
        let confirmed = readings.filter { $0.day == offset }
        guard let first = confirmed.first, let last = confirmed.last, assignment(on: day) == nil else { return nil }
        return first.pages.lowerBound...last.pages.upperBound
    }

    @discardableResult
    mutating func complete(_ range: ClosedRange<Int>, on day: Date) -> Bool {
        guard assignment(on: day) == range || overdue(on: day).contains(range) else { return false }
        let position = readings.firstIndex { $0.pages.lowerBound > range.lowerBound } ?? readings.endIndex
        readings.insert(Reading(pages: range, day: dayIndex(day)), at: position)
        return true
    }

    @discardableResult
    mutating func completePage(_ page: Int, on day: Date) -> Bool {
        let due = assignment(on: day)
        let eligible: ClosedRange<Int>?
        if due?.lowerBound == page {
            eligible = due
        } else if additionalPage(on: day) == page {
            eligible = page...page
        } else {
            eligible = overdue(on: day).first { $0.lowerBound == page }
        }
        guard let eligible else { return false }
        let endsAssignment = mode == .daily
            ? pagesRead(on: day) + 1 >= pagesPerDay || completedPageCount + 1 == Self.pageCount
            : page == eligible.upperBound
        let position = readings.firstIndex { $0.pages.lowerBound > page } ?? readings.endIndex
        readings.insert(Reading(pages: page...page, day: dayIndex(day), closesAssignment: endsAssignment), at: position)
        return true
    }

    fileprivate mutating func update(pace: Int, settings: VirdSettings, on day: Date) {
        if pace != editablePagesPerDay {
            let offset = max(0, dayIndex(day))
            paceAnchor = PaceAnchor(day: offset, scheduledPages: scheduledBefore(offset))
            mode = .daily
            pagesPerDay = pace
        }
        self.settings = settings
    }

    fileprivate var isValid: Bool {
        guard (1...12).contains(months), (1...Self.pageCount).contains(pagesPerDay),
              ReminderCalendar.start(started) == started,
              (0..<1440).contains(settings.endMinute), (0...24).contains(settings.hours),
              (0...23).contains(settings.start.hour), (0...59).contains(settings.start.minute),
              (-180...180).contains(settings.start.offsetMinutes) else { return false }
        var previousPage = 0
        for reading in readings {
            guard reading.pages.lowerBound > previousPage, reading.pages.upperBound <= Self.pageCount,
                  reading.day >= 0 else { return false }
            previousPage = reading.pages.upperBound
        }
        if mode == .xatm {
            let count = calendarDays
            let indices = Dictionary(uniqueKeysWithValues: (0..<count).map { (monthlyPages(at: $0, count: count), $0) })
            return readings.allSatisfy { reading in
                if reading.closesAssignment != nil { return reading.pages.count == 1 }
                guard let index = indices[reading.pages] else { return false }
                return reading.day >= index
            }
        }
        return true
    }
}

@MainActor
final class VirdStore: ObservableObject {
    @Published private(set) var plan: VirdPlan?
    @Published var error: String?

    private let file: URL
    private var isAvailable = true

    init(directory: URL? = nil) {
        let directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Qori", isDirectory: true)
        file = directory.appendingPathComponent("vird.json")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                let saved = try JSONDecoder().decode(VirdPlan.self, from: Data(contentsOf: file))
                plan = saved
            }
        } catch {
            isAvailable = false
            self.error = "Vird rejasini ochib bo‘lmadi."
        }
    }

    @discardableResult
    func save(_ value: VirdPlan) -> Bool {
        if var current = plan, current.id == value.id {
            // The settings sheet may have been opened before a reading was confirmed.
            current.settings = value.settings
            return persist(current)
        }
        return persist(value)
    }

    @discardableResult
    func updatePlan(id: UUID, pagesPerDay: Int, settings: VirdSettings, on day: Date = Date()) -> Bool {
        guard var current = plan, current.id == id else { return false }
        guard (1...VirdPlan.pageCount).contains(pagesPerDay) else {
            error = "Kunlik sahifalar sonini tekshiring."
            return false
        }
        current.update(pace: pagesPerDay, settings: settings, on: day)
        return persist(current)
    }

    @discardableResult
    func complete(_ pages: ClosedRange<Int>, planID: UUID, on day: Date = Date()) -> Bool {
        guard var current = plan, current.id == planID, current.complete(pages, on: day) else { return false }
        return persist(current)
    }

    func completePage(_ page: Int, planID: UUID, on day: Date = Date()) -> Bool {
        guard var current = plan, current.id == planID, current.completePage(page, on: day) else { return false }
        return persist(current)
    }

    private func persist(_ value: VirdPlan) -> Bool {
        guard isAvailable else {
            error = "Vird rejasini ochib bo‘lmadi."
            return false
        }
        guard value.isValid else {
            error = "Vird rejasi sozlamalarini tekshiring."
            return false
        }
        do {
            let data = try JSONEncoder().encode(value)
            #if os(iOS)
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: file, options: .atomic)
            #endif
            plan = value
            error = nil
            return true
        } catch {
            self.error = "Vird rejasini saqlab bo‘lmadi."
            return false
        }
    }
}
