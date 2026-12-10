import Foundation

struct AdviceBook: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let author: String
    let translator: String
    let description: String
    let pdf: String
    let corpus: String
}

struct AdvicePassage: Codable, Identifiable, Equatable {
    let id: String
    let text: String
    let pageStart: Int
    let pageEnd: Int
    let reference: String
    var chapter: String? = nil
    var kind: String? = nil
    var legacyIDs: [String]? = nil
    var hasChapter: Bool { chapter?.isEmpty == false }
    var isChapterNarration: Bool { kind == "narration" && hasChapter }
    var isBookChapter: Bool { kind == "chapter" && hasChapter }
    var sourceCitation: String {
        let location = chapter.flatMap { $0.isEmpty ? nil : $0 } ?? "Hadis raqami: \(reference)"
        return "\(location) · PDF sahifasi: \(pages)"
    }
    enum CodingKeys: String, CodingKey {
        case id, text, reference, chapter, kind
        case legacyIDs = "legacy_ids"
        case pageStart = "page_start", pageEnd = "page_end"
    }
    var pages: String { pageStart == pageEnd ? "\(pageStart)" : "\(pageStart)–\(pageEnd)" }
    var hadithNumber: Int? {
        let parts = reference.split(separator: "/", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count),
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let number = Int(parts[0]), number > 0,
              parts.allSatisfy({ (Int($0) ?? 0) > 0 }) else { return nil }
        return number
    }
}

struct AdviceCorpus: Codable {
    let title: String
    let author: String
    let translator: String
    let passages: [AdvicePassage]
    let hadiths: [AdvicePassage]

    enum CodingKeys: String, CodingKey { case title, author, translator, passages }

    init(title: String, author: String, translator: String, passages: [AdvicePassage]) {
        self.title = title
        self.author = author
        self.translator = translator
        self.passages = passages
        let usesKinds = passages.contains { $0.kind != nil }
        let order = passages.enumerated().compactMap { offset, passage -> (number: Int, offset: Int)? in
            if let number = passage.hadithNumber { return (number, offset) }
            let eligible = usesKinds ? (passage.isChapterNarration || passage.isBookChapter) : passage.hasChapter
            return eligible ? (offset + 1, offset) : nil
        }
        self.hadiths = order.sorted { ($0.number, $0.offset) < ($1.number, $1.offset) }.map { passages[$0.offset] }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(title: c.decode(String.self, forKey: .title), author: c.decode(String.self, forKey: .author),
                      translator: c.decode(String.self, forKey: .translator), passages: c.decode([AdvicePassage].self, forKey: .passages))
    }
}

struct SavedAdvice: Codable, Identifiable, Equatable {
    let book: AdviceBook
    let passage: AdvicePassage
    var id: String { "\(book.id)/\(passage.id)" }
    var shareText: String {
        var source = [book.title]
        if passage.hadithNumber != nil { source.append("\(passage.reference)-hadis") }
        if let chapter = passage.chapter, !chapter.isEmpty { source.append(chapter) }
        source.append("PDF sahifasi: \(passage.pages)")
        return passage.text + "\n\n" + source.joined(separator: " · ")
    }
}

enum AdviceOrder: String, Codable, CaseIterable {
    case sequential, random
    var title: String { self == .sequential ? "Ketma-ket" : "Tasodifiy" }
}

struct AdvicePreferences: Codable, Equatable {
    var hours = 4
    var startMinute = 8 * 60
    var endMinute = 22 * 60
    var selectedBooks: Set<String> = []
    var order: AdviceOrder = .sequential
    var notificationsEnabled = true
    var soundEnabled = true

    init() {}
    enum CodingKeys: String, CodingKey {
        case hours, startMinute, endMinute, selectedBooks, order, notificationsEnabled, soundEnabled
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hours = min(24, max(1, try c.decodeIfPresent(Int.self, forKey: .hours) ?? 4))
        startMinute = min(1439, max(0, try c.decodeIfPresent(Int.self, forKey: .startMinute) ?? 480))
        endMinute = min(1439, max(0, try c.decodeIfPresent(Int.self, forKey: .endMinute) ?? 1320))
        selectedBooks = try c.decodeIfPresent(Set<String>.self, forKey: .selectedBooks) ?? []
        // Legacy "random" remains decodable, but all new deliveries are sequential.
        order = .sequential
        notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
    }
    var interval: TimeInterval { Double(max(1, hours)) * 3600 }
    func allowsRefresh(at date: Date, calendar: Calendar = .current) -> Bool {
        let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        if startMinute == endMinute { return true }
        if startMinute > endMinute { return minute >= startMinute || minute < endMinute }
        return minute >= startMinute && minute < endMinute
    }
    func nextAllowed(onOrAfter date: Date, calendar: Calendar = .current) -> Date {
        if allowsRefresh(at: date, calendar: calendar) { return date }
        let start = DateComponents(hour: startMinute / 60, minute: startMinute % 60, second: 0)
        var cursor = date.addingTimeInterval(-1)
        while let candidate = calendar.nextDate(after: cursor, matching: start,
                                                matchingPolicy: .nextTime, repeatedTimePolicy: .first) {
            // A spring-forward jump may erase the entire daily window.
            if allowsRefresh(at: candidate, calendar: calendar) { return candidate }
            cursor = candidate
        }
        return date
    }
}

struct AdviceDelivery: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var advice: SavedAdvice
    var dueAt: Date
    var readAt: Date?
    var activatedAt: Date?
    var number: Int
    func isDue(at date: Date) -> Bool { activatedAt != nil || dueAt <= date }
}

struct AdviceQueue: Codable, Equatable {
    var items: [AdviceDelivery] = []
    var usedPassageIDs: Set<String> = []
    var pausedUntilRead = false
    var nextDueAt: Date?
    var lastBookID: String?
    var timeZoneID: String?
    var nextNumber = 1

    /// Called after reconciliation; state changes restart the caller separately.
    func nextRefresh(after date: Date) -> Date? {
        items.lazy.filter { $0.readAt == nil && $0.activatedAt == nil }.map { max(date, $0.dueAt) }.min()
    }

    func unread(at date: Date) -> [AdviceDelivery] {
        items.filter { $0.readAt == nil && $0.isDue(at: date) }
    }
    func latestUnread(at date: Date) -> AdviceDelivery? {
        unread(at: date).max { $0.number < $1.number }
    }
    var readHistory: [AdviceDelivery] {
        items.filter { $0.readAt != nil }.sorted {
            if $0.readAt == $1.readAt { return $0.number > $1.number }
            return ($0.readAt ?? .distantPast) > ($1.readAt ?? .distantPast)
        }
    }
    private mutating func activate(at date: Date) {
        for index in items.indices where items[index].activatedAt == nil && items[index].dueAt <= date {
            items[index].activatedAt = items[index].dueAt
        }
        if unread(at: date).count >= 3 { pausedUntilRead = true }
    }
    mutating func markRead(id: String, at date: Date, preferences: AdvicePreferences, calendar: Calendar = .current) {
        guard let index = items.firstIndex(where: { $0.id == id && $0.readAt == nil && $0.isDue(at: date) }) else { return }
        activate(at: date)
        items[index].readAt = date
        if pausedUntilRead && unread(at: date).isEmpty {
            pausedUntilRead = false
            nextDueAt = preferences.nextAllowed(onOrAfter: date.addingTimeInterval(preferences.interval), calendar: calendar)
        }
    }
    mutating func reconfigure(at date: Date, old: AdvicePreferences, new: AdvicePreferences, calendar: Calendar = .current) {
        activate(at: date)
        guard old.hours != new.hours || old.startMinute != new.startMinute || old.endMinute != new.endMinute ||
                old.order != new.order || old.selectedBooks != new.selectedBooks else { return }
        releaseFuture(at: date)
        nextDueAt = new.nextAllowed(onOrAfter: items.isEmpty ? date : date.addingTimeInterval(new.interval), calendar: calendar)
    }
    private mutating func releaseFuture(at date: Date) {
        let future = items.filter { $0.readAt == nil && !$0.isDue(at: date) }
        usedPassageIDs.subtract(future.map(\.advice.id))
        items.removeAll { $0.readAt == nil && !$0.isDue(at: date) }
        lastBookID = items.last?.advice.book.id
        nextNumber = (items.map(\.number).max() ?? 0) + 1
    }
    mutating func suspend(at date: Date) {
        activate(at: date)
        releaseFuture(at: date)
        nextDueAt = nil
    }
    mutating func resume(at date: Date, preferences: AdvicePreferences, calendar: Calendar = .current) {
        nextDueAt = preferences.nextAllowed(onOrAfter: date.addingTimeInterval(preferences.interval), calendar: calendar)
    }
    mutating func migrateToHadiths(at date: Date, preferences: AdvicePreferences,
                                  corpora: [String: AdviceCorpus], calendar: Calendar = .current) {
        activate(at: date)
        let firstFutureDate = items.filter { $0.readAt == nil && !$0.isDue(at: date) }.map(\.dueAt).min()
        releaseFuture(at: date)
        let allowed = corpora.mapValues { Set($0.hadiths.map(\.id)) }
        items.removeAll { item in
            (!item.advice.passage.hasChapter && item.advice.passage.hadithNumber == nil) ||
            allowed[item.advice.book.id].map { !$0.contains(item.advice.passage.id) } == true
        }
        usedPassageIDs = usedPassageIDs.filter { id in
            guard let separator = id.firstIndex(of: "/") else { return false }
            let bookID = String(id[..<separator])
            let passageID = String(id[id.index(after: separator)...])
            return allowed[bookID]?.contains(passageID) ?? true
        }
        lastBookID = items.last?.advice.book.id
        nextNumber = (items.map(\.number).max() ?? 0) + 1
        if unread(at: date).isEmpty { pausedUntilRead = false }
        if items.isEmpty { nextDueAt = preferences.nextAllowed(onOrAfter: date, calendar: calendar) }
        else if let firstFutureDate {
            nextDueAt = preferences.nextAllowed(onOrAfter: max(date, firstFutureDate), calendar: calendar)
        }
    }
    mutating func reconcile(at date: Date, preferences: AdvicePreferences, books: [AdviceBook],
                            corpora: [String: AdviceCorpus], calendar: Calendar = .current) {
        activate(at: date)
        if let zone = timeZoneID, zone != calendar.timeZone.identifier {
            releaseFuture(at: date)
            nextDueAt = preferences.nextAllowed(onOrAfter: date.addingTimeInterval(preferences.interval), calendar: calendar)
        }
        timeZoneID = calendar.timeZone.identifier
        guard !pausedUntilRead else { return }
        var pending = items.lazy.filter { $0.readAt == nil }.count
        guard pending < 3 else { return }
        let selected = books.filter { preferences.selectedBooks.contains($0.id) && corpora[$0.id]?.hadiths.isEmpty == false }
        guard !selected.isEmpty else { return }
        while pending < 3 {
            func nextAdvice() -> SavedAdvice? {
                let start = lastBookID.flatMap { last in selected.firstIndex { $0.id == last } }.map { $0 + 1 } ?? 0
                for offset in selected.indices {
                    let book = selected[(start + offset) % selected.count]
                    if let passage = corpora[book.id]?.hadiths.first(where: { !usedPassageIDs.contains("\(book.id)/\($0.id)") }) {
                        return SavedAdvice(book: book, passage: passage)
                    }
                }
                return nil
            }
            var advice = nextAdvice()
            if advice == nil {
                // Never start another cycle while a previous delivery remains unread/future.
                guard pending == 0 else { break }
                nextDueAt = max(nextDueAt ?? date, date.addingTimeInterval(preferences.interval))
                for book in selected {
                    for passage in corpora[book.id]?.hadiths ?? [] { usedPassageIDs.remove("\(book.id)/\(passage.id)") }
                }
                advice = nextAdvice()
            }
            guard let advice else { break }
            let due = preferences.nextAllowed(onOrAfter: nextDueAt ?? date, calendar: calendar)
            items.append(AdviceDelivery(advice: advice, dueAt: due, number: nextNumber))
            pending += 1
            nextNumber += 1
            usedPassageIDs.insert(advice.id)
            lastBookID = advice.book.id
            nextDueAt = preferences.nextAllowed(onOrAfter: due.addingTimeInterval(preferences.interval), calendar: calendar)
        }
        activate(at: date)
    }
}

struct AdviceState: Codable, Equatable {
    var modulePausedAt: Date?
    var hadithVersion = 1
    var preferences = AdvicePreferences()
    var saved: [SavedAdvice] = []
    var queue = AdviceQueue()
    // Decoded only to migrate pre-queue installations without losing their current excerpt.
    var current: SavedAdvice?
    var shownAt: Date?
    init() {}
    enum CodingKeys: String, CodingKey { case preferences, saved, queue, current, shownAt, hadithVersion, modulePausedAt }
    private struct AnyKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if c.allKeys.isEmpty, !(try decoder.container(keyedBy: AnyKey.self)).allKeys.isEmpty {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "Unrecognized Nasihat state"))
        }
        modulePausedAt = try c.decodeIfPresent(Date.self, forKey: .modulePausedAt)
        hadithVersion = try c.decodeIfPresent(Int.self, forKey: .hadithVersion) ?? 0
        guard (0...1).contains(hadithVersion) else {
            throw DecodingError.dataCorruptedError(forKey: .hadithVersion, in: c, debugDescription: "Unsupported Nasihat state version")
        }
        preferences = try c.decodeIfPresent(AdvicePreferences.self, forKey: .preferences) ?? AdvicePreferences()
        saved = try c.decodeIfPresent([SavedAdvice].self, forKey: .saved) ?? []
        queue = try c.decodeIfPresent(AdviceQueue.self, forKey: .queue) ?? AdviceQueue()
        current = try c.decodeIfPresent(SavedAdvice.self, forKey: .current)
        shownAt = try c.decodeIfPresent(Date.self, forKey: .shownAt)
    }
}
