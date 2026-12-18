import Foundation
import Combine

@MainActor
final class LedgerStore: ObservableObject {
    static let shared = LedgerStore()
    @Published private(set) var state = LedgerState()
    @Published private(set) var isAvailable = true
    @Published var error: String?
    @Published private(set) var undoDeadline: Date?
    private var deletedEntry: (entry: LedgerEntry, offset: Int)?
    private(set) var repaid: [UUID: Int64] = [:]
    private(set) var payCycles: [LedgerPayCycle] = []
    var periodMode: LedgerPeriodMode { state.periodMode ?? .calendar }
    var defaultFilter: LedgerFilter {
        LedgerFilter(paySelection: periodMode == .salary ? .current : nil)
    }
    private let file: URL
    private let clock: () -> Date

    init(directory: URL? = nil, clock: @escaping () -> Date = { Date() }) {
        let directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hisob", isDirectory: true)
        file = directory.appendingPathComponent("ledger.json")
        self.clock = clock
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                var loaded = try JSONDecoder().decode(LedgerState.self, from: Data(contentsOf: file))
                try Self.validate(loaded)
                loaded.version = max(loaded.version, 2)
                for category in LedgerCategory.loanCategories where !loaded.categories.contains(where: { $0.id == category.id }) {
                    loaded.categories.append(category)
                }
                repaid = try Self.repayments(in: loaded.entries)
                payCycles = Self.cycles(in: loaded.entries)
                state = loaded
            }
        } catch {
            isAvailable = false
            self.error = LedgerError.unavailable.localizedDescription
        }
    }

    private static func validate(_ state: LedgerState) throws {
        guard (1...3).contains(state.version), abs(Decimal(state.openingBalance)) <= Decimal(LedgerMoney.maximum),
              Set(state.entries.map(\.id)).count == state.entries.count,
              Set(state.categories.map(\.id)).count == state.categories.count,
              state.categories.allSatisfy({ !$0.id.isEmpty && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { throw LedgerError.unavailable }
        for entry in state.entries {
            if let month = entry.salaryMonth {
                guard entry.payMonth != nil, LedgerDate.date(month + "-01") != nil else { throw LedgerError.unavailable }
            }
            guard entry.amount > 0, entry.amount <= LedgerMoney.maximum,
                  !entry.isPlanned || (entry.kind == .expense && !entry.isLoan),
                  LedgerDate.date(entry.day) != nil, (entry.fromVoice == true || entry.note.count <= 300),
                  state.categories.contains(where: { $0.id == entry.categoryID && $0.kind == entry.kind }) else { throw LedgerError.unavailable }
        }
        for (kind, id) in [(LedgerKind.expense, state.defaultExpenseCategoryID), (.income, state.defaultIncomeCategoryID)] {
            if let id {
                guard state.categories.contains(where: { $0.id == id && $0.kind == kind && !$0.isArchived }) else {
                    throw LedgerError.unavailable
                }
            }
        }
    }
    // Check the complete loan relationship on load, edit, deletion and undo.
    private static func repayments(in entries: [LedgerEntry]) throws -> [UUID: Int64] {
        var loans: [UUID: LedgerEntry] = [:]
        var paid: [UUID: Int64] = [:]
        for entry in entries {
            if !entry.isLoan {
                guard entry.dueDay == nil && entry.loanID == nil else { throw LedgerError.invalidLoan }
            } else if entry.loanID == nil {
                guard let due = entry.dueDay, due >= entry.day, LedgerDate.date(due) != nil else { throw LedgerError.invalidLoan }
                loans[entry.id] = entry
            }
        }
        for entry in entries {
            guard let id = entry.loanID else { continue }
            guard entry.dueDay == nil, let loan = loans[id], loan.kind != entry.kind,
                  loan.day <= entry.day, entry.amount <= loan.amount - paid[id, default: 0] else { throw LedgerError.invalidLoan }
            paid[id, default: 0] += entry.amount
        }
        return paid
    }
    func remaining(_ loan: LedgerEntry) -> Int64 { loan.amount - repaid[loan.id, default: 0] }
    func loan(for entry: LedgerEntry) -> LedgerEntry? {
        guard entry.isLoan else { return nil }
        guard let parent = entry.loanID else { return entry }
        return state.entries.first { $0.id == parent }
    }

    private func commit(_ next: LedgerState) throws {
        let nextRepaid = try Self.repayments(in: next.entries)
        // Publish the corresponding balances only after the ledger is durable.
        let data = try JSONEncoder().encode(next)
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: file, options: .atomic)
        #endif
        repaid = nextRepaid
        payCycles = Self.cycles(in: next.entries)
        state = next
    }

    var voiceDrafts: [LedgerVoiceDraft] { state.voiceDrafts ?? [] }

    func voiceFile(_ id: UUID) -> URL {
        file.deletingLastPathComponent().appendingPathComponent("Voice", isDirectory: true)
            .appendingPathComponent(id.uuidString + ".m4a")
    }

    func registerRecording(_ id: UUID, mode: LedgerVoiceMode = .automatic) throws {
        guard isAvailable, FileManager.default.fileExists(atPath: voiceFile(id).path),
              !state.entries.contains(where: { $0.id == id }),
              !voiceDrafts.contains(where: { $0.id == id }) else { throw LedgerError.unavailable }
        var next = state
        let now = clock()
        next.voiceDrafts = [.init(id: id, createdAt: now, day: LedgerDate.key(now), captureMode: mode)] + voiceDrafts
        try commit(next)
    }

    func updateVoiceDraft(_ id: UUID, change: (inout LedgerVoiceDraft) -> Void) throws {
        guard isAvailable, var drafts = state.voiceDrafts,
              let index = drafts.firstIndex(where: { $0.id == id }) else { throw LedgerError.missingEntry }
        change(&drafts[index])
        var next = state
        next.voiceDrafts = drafts
        try commit(next)
    }

    private func voiceEntry(for draft: LedgerVoiceDraft) throws -> LedgerEntry {
        let fields = draft.fields
        let amount = try LedgerMoney.parse(fields.amount)
        guard let category = category(fields.categoryID), !category.isArchived,
              !category.isLoan, category.kind == fields.kind else { throw LedgerError.invalidCategory }
        guard LedgerDate.date(fields.day) != nil else { throw LedgerError.invalidDate }
        return LedgerEntry(id: draft.id, kind: fields.kind, amount: amount, categoryID: category.id,
                           note: fields.note, day: fields.day, createdAt: clock(), fromVoice: true)
    }

    func canConfirmVoiceDraft(_ draft: LedgerVoiceDraft) -> Bool {
        guard isAvailable, voiceDrafts.contains(where: { $0.id == draft.id }),
              !state.entries.contains(where: { $0.id == draft.id }) else { return false }
        return (try? voiceEntry(for: draft)) != nil
    }

    func confirmVoiceDrafts(_ ids: Set<UUID>) throws {
        guard isAvailable else { throw LedgerError.unavailable }
        guard !ids.isEmpty else { throw LedgerError.missingEntry }
        // Drafts are stored newest first, ledger entries in recording order.
        let selected = voiceDrafts.reversed().filter { ids.contains($0.id) }
        guard selected.count == ids.count, Set(selected.map(\.id)) == ids,
              !state.entries.contains(where: { ids.contains($0.id) }) else { throw LedgerError.missingEntry }
        let entries = try selected.map(voiceEntry(for:))
        var next = state
        next.entries.append(contentsOf: entries)
        next.voiceDrafts = voiceDrafts.filter { !ids.contains($0.id) }
        try commit(next)
        for draft in selected { try? FileManager.default.removeItem(at: voiceFile(draft.id)) }
    }

    func finishVoiceDraft(_ id: UUID, confirm: Bool) throws {
        if confirm { return try confirmVoiceDrafts([id]) }
        guard isAvailable, voiceDrafts.contains(where: { $0.id == id }) else { throw LedgerError.missingEntry }
        var next = state
        next.voiceDrafts = voiceDrafts.filter { $0.id != id }
        try commit(next)
        try? FileManager.default.removeItem(at: voiceFile(id))
    }

    private static func cycles(in entries: [LedgerEntry]) -> [LedgerPayCycle] {
        var starts: [String: LedgerPosition] = [:]
        var firstOffset: [String: Int] = [:]
        for (offset, entry) in entries.enumerated() {
            if !entry.isPlanned && firstOffset[entry.day] == nil { firstOffset[entry.day] = offset }
            if let month = entry.payMonth {
                let position = LedgerPosition(day: entry.day, offset: offset)
                starts[month] = min(starts[month] ?? position, position)
            }
        }
        let ordered = starts.sorted { ($0.value.day, $0.key) < ($1.value.day, $1.key) }
        var cycles: [LedgerPayCycle] = []
        var nextStart: LedgerPosition?
        for (month, start) in ordered.reversed() {
            let lastDay = nextStart.flatMap { next -> Date? in
                guard let payday = LedgerDate.date(next.day) else { return nil }
                if start.day == next.day || firstOffset[next.day] != next.offset { return payday }
                return LedgerDate.calendar.date(byAdding: .day, value: -1, to: payday)
            }
            // A backfilled salary for an earlier month cannot reopen it after the later one starts.
            let boundary = min(start, nextStart ?? start)
            cycles.append(LedgerPayCycle(id: month, start: boundary, nextStart: nextStart, lastDay: lastDay))
            nextStart = boundary
        }
        return cycles.reversed()
    }

    func cycle(for selection: LedgerPaySelection?) -> LedgerPayCycle? {
        switch selection {
        case .current:
            let today = LedgerDate.key(clock())
            return payCycles.last { $0.firstDay <= today }
        case .month(let id): return payCycles.first { $0.id == id }
        case .months, nil: return nil
        }
    }

    func adjacentSalaryOverviewMonth(from filter: LedgerFilter, step: Int) -> LedgerFilter? {
        let currentCycle = cycle(for: .current)
        let currentMonth = currentCycle?.id ?? LedgerMonth(clock()).key
        let selectedMonth = filter.paySelection == .current ? currentMonth
            : cycle(for: filter.paySelection)?.id ?? LedgerMonth(filter.start).key

        var months = Set(payCycles.map(\.id))
        for entry in state.entries where entry.payMonth == nil {
            months.insert(String(entry.day.prefix(7)))
        }
        // Keep the starting overview reachable even before the first salary arrives.
        months.insert(currentMonth)
        let adjacent = step < 0 ? months.filter { $0 < selectedMonth }.max()
                                : months.filter { $0 > selectedMonth }.min()
        guard let adjacent, let start = LedgerDate.date(adjacent + "-01") else { return nil }
        var target = filter
        target.start = start
        target.paySelection = nil
        if adjacent == currentMonth {
            target.paySelection = .current
        } else if payCycles.contains(where: { $0.id == adjacent }) {
            target.paySelection = .month(adjacent)
        }
        return target
    }

    func closingBalance(for filter: LedgerFilter) -> (date: Date, totals: LedgerTotals, amount: Decimal) {
        let cycle = cycle(for: filter.paySelection)
        let date: Date
        if let cycle {
            date = cycle.lastDay ?? max(clock(), LedgerDate.date(cycle.firstDay)!)
        } else {
            date = filter.paySelection == nil ? filter.days.upperBound : clock()
        }

        let totals: LedgerTotals
        if let cycle, let next = cycle.nextStart {
            let sharedMonths = Set(payCycles.filter { $0.firstDay == cycle.firstDay }.map(\.id))
            totals = LedgerTotals(state.entries.enumerated().compactMap { offset, entry in
                if cycle.firstDay == next.day, entry.day == next.day,
                   let month = entry.payMonth, sharedMonths.contains(month) {
                    return month <= cycle.id ? entry : nil
                }
                return LedgerPosition(day: entry.day, offset: offset) < next ? entry : nil
            })
        } else {
            totals = self.totals(through: date)
        }
        return (date, totals, Decimal(state.openingBalance) + totals.difference)
    }
    private func perform(_ action: () throws -> Void) -> Bool {
        do {
            guard isAvailable else { throw LedgerError.unavailable }
            try action()
            if error != nil { error = nil }
            return true
        }
        catch { self.error = error.localizedDescription; return false }
    }
    func category(_ id: String) -> LedgerCategory? { state.categories.first { $0.id == id } }
    func categorySelectionLabel(_ ids: Set<String>) -> String {
        if ids.isEmpty { return "Barchasi" }
        if ids.count == 1, let id = ids.first, let category = category(id) { return category.displayName }
        return "\(ids.count) ta kategoriya"
    }
    func categories(_ kind: LedgerKind, includeArchived: Bool = false) -> [LedgerCategory] {
        state.categories.filter { $0.kind == kind && (includeArchived || !$0.isArchived) }
    }
    func defaultCategory(_ kind: LedgerKind) -> LedgerCategory? {
        let id = kind == .expense ? state.defaultExpenseCategoryID : state.defaultIncomeCategoryID
        let available = categories(kind)
        return available.first { $0.id == id } ?? available.first
    }
    func categoryUsageCount(_ id: String) -> Int { state.entries.lazy.filter { $0.categoryID == id }.count }
    func categoryHasHistory(_ id: String) -> Bool {
        state.entries.contains { $0.categoryID == id } || (deletedEntry?.entry.categoryID == id && (undoDeadline.map { clock() < $0 } ?? false))
    }
    @discardableResult
    func setDefaultCategory(_ id: String) -> Bool {
        perform {
            guard let category = category(id), !category.isArchived else { throw LedgerError.invalidCategory }
            guard !category.isLoan else { throw LedgerError.invalidCategory }
            let current = category.kind == .expense ? state.defaultExpenseCategoryID : state.defaultIncomeCategoryID
            guard current != id else { return }
            var next = state
            if category.kind == .expense { next.defaultExpenseCategoryID = id }
            else { next.defaultIncomeCategoryID = id }
            try commit(next)
        }
    }
    @discardableResult
    func deleteCategory(_ id: String) -> Bool {
        perform {
            guard let category = category(id), !category.isArchived else { throw LedgerError.invalidCategory }
            guard !category.isFallback && !category.isLoan && !(periodMode == .salary && id == LedgerCategory.salaryID)
            else { throw LedgerError.protectedCategory }
            var next = state
            if categoryHasHistory(id) {
                next.categories[next.categories.firstIndex { $0.id == id }!].isArchived = true
            } else { next.categories.removeAll { $0.id == id } }
            if defaultCategory(category.kind)?.id == id {
                let fallbackID = category.kind.rawValue + ".other"
                guard next.categories.contains(where: { $0.id == fallbackID && $0.kind == category.kind && !$0.isArchived }) else {
                    throw LedgerError.invalidCategory
                }
                if category.kind == .expense { next.defaultExpenseCategoryID = fallbackID }
                else { next.defaultIncomeCategoryID = fallbackID }
            }
            try commit(next)
        }
    }
    var balance: Decimal { Decimal(state.openingBalance) + totals().difference }
    func totals(through date: Date) -> LedgerTotals {
        let cutoff = LedgerDate.key(date)
        return LedgerTotals(state.entries.filter { $0.day <= cutoff })
    }
    func balance(through date: Date) -> Decimal {
        Decimal(state.openingBalance) + totals(through: date).difference
    }
    func totals(month: LedgerMonth? = nil) -> LedgerTotals {
        guard let month else { return LedgerTotals(state.entries) }
        let prefix = month.key + "-"
        return LedgerTotals(state.entries.filter { $0.day.hasPrefix(prefix) })
    }
    func historyEntries(filter: LedgerFilter, kind: LedgerKind? = nil, query: String = "", newestFirst: Bool = true) -> [LedgerEntry] {
        entries(filter: filter, kind: kind, query: query, newestFirst: newestFirst).filter { $0.loanID == nil }
    }
    func entries(filter: LedgerFilter, kind: LedgerKind? = nil, query: String = "", newestFirst: Bool = true) -> [LedgerEntry] {
        if let selection = filter.paySelection {
            let cycles: [LedgerPayCycle]
            if case .months(let ids) = selection {
                cycles = payCycles.filter { ids.contains($0.id) }
            } else {
                cycles = cycle(for: selection).map { [$0] } ?? []
            }
            guard !cycles.isEmpty else {
                guard selection == .current else { return [] }
                return entries(kind: kind, categoryIDs: filter.categoryIDs, query: query, newestFirst: newestFirst,
                               matching: { _, entry in entry.isPlanned && (self.payCycles.first.map { entry.day < $0.firstDay } ?? true) })
            }
            let today = LedgerDate.key(clock())
            let selectedIDs = Set(cycles.map(\.id))
            let periods = cycles.map { cycle in
                (cycle, max(cycle.firstDay, today, cycle.lastDay.map(LedgerDate.key) ?? cycle.firstDay))
            }
            return entries(kind: kind, categoryIDs: filter.categoryIDs, query: query, newestFirst: newestFirst,
                           matching: { offset, entry in
                if let month = entry.payMonth { return selectedIDs.contains(month) }
                let position = LedgerPosition(day: entry.day, offset: offset)
                return periods.contains { cycle, asOf in
                    if entry.isPlanned {
                        let withinEnd = cycle.nextStart.map { entry.day < $0.day } ?? true
                        return withinEnd && (selection == .current || entry.day >= cycle.firstDay)
                    }
                    return entry.day <= asOf && position >= cycle.start && (cycle.nextStart.map { position < $0 } ?? true)
                }
            })
        }
        if !filter.calendarMonthIDs.isEmpty {
            return entries(kind: kind, categoryIDs: filter.categoryIDs, query: query, newestFirst: newestFirst,
                           matching: { _, entry in filter.calendarMonthIDs.contains(String(entry.day.prefix(7))) })
        }
        let days = filter.days
        return entries(kind: kind, categoryIDs: filter.categoryIDs, query: query,
                       from: days.lowerBound, through: days.upperBound, newestFirst: newestFirst)
    }
    func entries(month: LedgerMonth? = nil, kind: LedgerKind? = nil, categoryIDs: Set<String> = [],
                 query: String = "", from: Date? = nil, through: Date? = nil, newestFirst: Bool = true,
                 matching: (Int, LedgerEntry) -> Bool = { _, _ in true }) -> [LedgerEntry] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = from.map(LedgerDate.key), upper = through.map(LedgerDate.key)
        let monthPrefix = month.map { $0.key + "-" }
        let matches = state.entries.enumerated().filter { offset, entry in
            matching(offset, entry) && (monthPrefix.map { entry.day.hasPrefix($0) } ?? true) && (kind == nil || entry.kind == kind) &&
            (categoryIDs.isEmpty || categoryIDs.contains(entry.categoryID)) &&
            (lower.map { entry.day >= $0 } ?? true) && (upper.map { entry.day <= $0 } ?? true) &&
            (query.isEmpty || entry.note.localizedCaseInsensitiveContains(query) ||
             category(entry.categoryID)?.name.localizedCaseInsensitiveContains(query) == true)
        }.map(\.element)
        guard newestFirst else { return matches }
        return matches.sorted {
            if $0.day != $1.day { return $0.day > $1.day }
            if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }
    }
    func expenseCategories(month: LedgerMonth) -> [LedgerCategoryTotal] {
        expenseCategories(entries: entries(month: month, newestFirst: false))
    }
    func expenseCategories(entries: [LedgerEntry]) -> [LedgerCategoryTotal] {
        categoryTotals(for: .expense, entries: entries)
    }

    func categoryTotals(for kind: LedgerKind, entries: [LedgerEntry]) -> [LedgerCategoryTotal] {
        var amounts: [String: Decimal] = [:]
        for entry in entries where entry.kind == kind && !entry.isLoan && !entry.isPlanned {
            amounts[entry.categoryID, default: 0] += Decimal(entry.amount)
        }
        return categories(kind, includeArchived: true).compactMap { category -> LedgerCategoryTotal? in
            guard let amount = amounts[category.id] else { return nil }
            return LedgerCategoryTotal(category: category, amount: amount)
        }.sorted { $0.amount == $1.amount ? $0.category.name < $1.category.name : $0.amount > $1.amount }
    }
    @discardableResult
    func setOpeningBalance(_ amount: String, periodMode newMode: LedgerPeriodMode? = nil) -> Bool {
        perform {
            let value = try LedgerMoney.parse(amount, signed: true)
            let mode = newMode ?? periodMode
            guard value != state.openingBalance || mode != periodMode else { return }
            var next = state
            next.openingBalance = value
            next.periodMode = mode
            if mode == .salary {
                if let i = next.categories.firstIndex(where: { $0.id == LedgerCategory.salaryID }) {
                    next.categories[i].isArchived = false
                } else if let salary = LedgerCategory.defaults.first(where: { $0.id == LedgerCategory.salaryID }) {
                    next.categories.append(salary)
                }
            }
            try commit(next)
        }
    }
    @discardableResult
    func addCategory(name: String, kind: LedgerKind) -> Bool {
        perform {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...30).contains(name.count), !categories(kind).contains(where: {
                $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }) else { throw LedgerError.duplicateCategory }
            var next = state
            let id = UUID().uuidString
            guard category(id) == nil else { throw LedgerError.duplicateCategory }
            next.categories.append(.init(id: id, name: name, kind: kind, symbol: "tag"))
            try commit(next)
        }
    }
    private func validatedNote(_ note: String, categoryID: String, kind: LedgerKind, entryID id: UUID?) throws -> String {
        guard let category = category(categoryID), category.kind == kind else { throw LedgerError.invalidCategory }
        if category.isArchived {
            guard let id, state.entries.contains(where: { $0.id == id && $0.categoryID == categoryID && $0.kind == kind }) else {
                throw LedgerError.invalidCategory
            }
        }
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard note.count <= 300 || state.entries.contains(where: { $0.id == id && $0.fromVoice == true }) else { throw LedgerError.invalidNote }
        return note
    }

    @discardableResult
    func saveEntry(id: UUID? = nil, kind: LedgerKind, amount: String, categoryID: String, note: String, date: Date,
                   dueDate: Date? = nil, loanID: UUID? = nil, salaryMonth: String? = nil,
                   isPlanned: Bool = false) -> Bool {
        perform {
            let value = try LedgerMoney.parse(amount)
            let note = try validatedNote(note, categoryID: categoryID, kind: kind, entryID: id)
            guard !isPlanned || (kind == .expense && categoryID != kind.loanCategoryID) else { throw LedgerError.invalidCategory }
            let day = LedgerDate.key(date)
            guard LedgerDate.date(day) != nil else { throw LedgerError.invalidDate }
            if let salaryMonth {
                guard categoryID == LedgerCategory.salaryID, LedgerDate.date(salaryMonth + "-01") != nil
                else { throw LedgerError.invalidDate }
            }
            var next = state
            if isPlanned { next.version = 3 }
            if let id {
                guard let index = next.entries.firstIndex(where: { $0.id == id }) else { throw LedgerError.missingEntry }
                let current = next.entries[index]
                let edited = LedgerEntry(id: id, kind: kind, amount: value, categoryID: categoryID,
                                         note: note, day: day, createdAt: current.createdAt, dueDay: dueDate.map(LedgerDate.key), fromVoice: current.fromVoice, loanID: loanID,
                                         salaryMonth: categoryID == LedgerCategory.salaryID ? salaryMonth ?? current.salaryMonth : nil,
                                         status: isPlanned ? .planned : nil)
                guard current.isPlanned == isPlanned else { throw LedgerError.missingEntry }
                guard current != edited else { return }
                next.entries[index] = edited
            } else {
                let entry = LedgerEntry(kind: kind, amount: value, categoryID: categoryID, note: note, day: day, createdAt: clock(), dueDay: dueDate.map(LedgerDate.key), loanID: loanID, salaryMonth: salaryMonth, status: isPlanned ? .planned : nil)
                guard !next.entries.contains(where: { $0.id == entry.id }) else { throw LedgerError.unavailable }
                next.entries.append(entry)
            }
            try commit(next)
        }
    }
    @discardableResult
    func confirmPlanned(_ id: UUID, amount: String, date: Date, categoryID: String, note: String) -> Bool {
        perform {
            guard let index = state.entries.firstIndex(where: { $0.id == id && $0.isPlanned }) else { throw LedgerError.missingEntry }
            let day = LedgerDate.key(date)
            guard LedgerDate.date(day) != nil, day <= LedgerDate.key(clock()) else { throw LedgerError.invalidDate }
            var next = state
            var entry = next.entries.remove(at: index)
            entry.amount = try LedgerMoney.parse(amount)
            guard categoryID != LedgerKind.expense.loanCategoryID else { throw LedgerError.invalidCategory }
            entry.note = try validatedNote(note, categoryID: categoryID, kind: .expense, entryID: id)
            entry.categoryID = categoryID
            entry.day = day
            entry.createdAt = clock()
            entry.status = nil
            next.entries.append(entry)
            try commit(next)
        }
    }
    @discardableResult
    func deleteEntry(_ id: UUID) -> Bool {
        perform {
            guard let index = state.entries.firstIndex(where: { $0.id == id }) else { throw LedgerError.missingEntry }
            var next = state
            let entry = next.entries.remove(at: index)
            try commit(next)
            deletedEntry = (entry, index)
            undoDeadline = clock().addingTimeInterval(10)
        }
    }
    @discardableResult
    func undoDeletion() -> Bool {
        guard let deletedEntry, let deadline = undoDeadline, clock() < deadline else {
            clearUndo(); return false
        }
        return perform {
            let entry = deletedEntry.entry
            var next = state
            guard !next.entries.contains(where: { $0.id == entry.id }) else { throw LedgerError.missingEntry }
            guard category(entry.categoryID)?.kind == entry.kind else { throw LedgerError.invalidCategory }
            next.entries.insert(entry, at: deletedEntry.offset)
            try commit(next)
            clearUndo()
        }
    }
    func clearUndo() { deletedEntry = nil; undoDeadline = nil }
}

#if os(iOS)
import UserNotifications

@MainActor
final class LedgerLoanAlerts: ObservableObject {
    private let prefix = "hisob.loan."
    private let center = UNUserNotificationCenter.current()
    private var task: Task<Void, Never>?
    @Published private(set) var issue: String?

    func refresh(store: LedgerStore, enabled: Bool, askPermission: Bool = false, limit: Int = 64) {
        guard store.isAvailable else { return }
        let previous = task
        previous?.cancel()
        task = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            do {
                let today = LedgerDate.key(Date())
                let loans = enabled ? store.state.entries.filter {
                    $0.dueDay.map { $0 >= today } == true && store.remaining($0) > 0
                }.sorted { ($0.dueDay!, $0.id.uuidString) < ($1.dueDay!, $1.id.uuidString) } : []
                var status = await center.notificationSettings().authorizationStatus
                if askPermission && !loans.isEmpty && status == .notDetermined {
                    _ = try await center.requestAuthorization(options: [.alert, .sound])
                    status = await center.notificationSettings().authorizationStatus
                }
                let pending = await center.pendingNotificationRequests()
                let delivered = await center.deliveredNotifications()
                try Task.checkCancellation()
                let allowed = [.authorized, .provisional, .ephemeral].contains(status)
                let own = pending.filter { $0.identifier.hasPrefix(prefix) }
                let capacity = min(limit, max(0, 64 - (pending.count - own.count)))
                let desired = allowed ? Array(loans.prefix(capacity)) : []
                let ids = Set(desired.map { prefix + $0.id.uuidString })
                center.removePendingNotificationRequests(withIdentifiers: own.map(\.identifier).filter { !ids.contains($0) })
                let openIDs = Set(store.state.entries.filter { enabled && $0.dueDay != nil && store.remaining($0) > 0 }.map { prefix + $0.id.uuidString })
                center.removeDeliveredNotifications(withIdentifiers: delivered.map { $0.request.identifier }.filter {
                    $0.hasPrefix(prefix) && !openIDs.contains($0)
                })
                for loan in desired {
                    try Task.checkCancellation()
                    guard let day = loan.dueDay, let date = LedgerDate.date(day) else { continue }
                    let id = prefix + loan.id.uuidString
                    let content = UNMutableNotificationContent()
                    content.title = loan.note.isEmpty ? "Qarz eslatmasi" : loan.note
                    let amount = LedgerMoney.text(Decimal(store.remaining(loan))) + " so‘m"
                    content.body = loan.kind == .expense ? "Bugun " + amount + " qaytishi kerak." : "Bugun " + amount + " qaytarishingiz kerak."
                    content.sound = .default
                    content.threadIdentifier = "hisob.loan"
                    let calendar = LedgerDate.calendar
                    let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date)!
                    let old = own.first { $0.identifier == id }
                    let trigger: UNNotificationTrigger
                    if morning > Date() {
                        trigger = UNCalendarNotificationTrigger(dateMatching: calendar.dateComponents([.year,.month,.day,.hour,.minute], from: morning), repeats: false)
                    } else {
                        // A loan entered after 09:00 on its due day gets one same-day reminder.
                        if old == nil && UserDefaults.standard.string(forKey: id) == day { continue }
                        trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
                    }
                    if old?.content != content || old?.trigger != trigger {
                        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                    }
                    UserDefaults.standard.set(day, forKey: id)
                }
                try Task.checkCancellation()
                if !allowed && !loans.isEmpty {
                    issue = "Qarz eslatmasini olish uchun Sozlamalarda bildirishnomalarga ruxsat bering."
                } else if desired.count < loans.count {
                    issue = "Hozir faqat eng yaqin qarzlar uchun eslatma qo‘yildi. Qolganlari uchun ilovani keyinroq oching."
                } else { issue = nil }
            } catch {
                if !Task.isCancelled { issue = "Qarz uchun eslatma qo‘yilmadi. Ilovani qayta ochib ko‘ring." }
            }
        }
    }
}
#endif
