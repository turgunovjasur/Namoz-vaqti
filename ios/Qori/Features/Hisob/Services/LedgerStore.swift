import Foundation
import Combine

@MainActor
final class LedgerStore: ObservableObject {
    @Published private(set) var state = LedgerState()
    @Published private(set) var isAvailable = true
    @Published var error: String?
    @Published private(set) var undoDeadline: Date?
    private var deletedEntry: LedgerEntry?
    private(set) var repaid: [UUID: Int64] = [:]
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
                loaded.version = 2
                for category in LedgerCategory.loanCategories where !loaded.categories.contains(where: { $0.id == category.id }) {
                    loaded.categories.append(category)
                }
                repaid = try Self.repayments(in: loaded.entries)
                state = loaded
            }
        } catch {
            isAvailable = false
            self.error = LedgerError.unavailable.localizedDescription
        }
    }

    private static func validate(_ state: LedgerState) throws {
        guard (1...2).contains(state.version), abs(Decimal(state.openingBalance)) <= Decimal(LedgerMoney.maximum),
              Set(state.entries.map(\.id)).count == state.entries.count,
              Set(state.categories.map(\.id)).count == state.categories.count,
              state.categories.allSatisfy({ !$0.id.isEmpty && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { throw LedgerError.unavailable }
        for entry in state.entries {
            guard entry.amount > 0, entry.amount <= LedgerMoney.maximum,
                  LedgerDate.date(entry.day) != nil, entry.note.count <= 300,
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
    var openLoans: [LedgerEntry] {
        state.entries.filter { $0.dueDay != nil && remaining($0) > 0 }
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
        state = next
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
        state.entries.contains { $0.categoryID == id } || (deletedEntry?.categoryID == id && (undoDeadline.map { clock() < $0 } ?? false))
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
            guard !category.isFallback && !category.isLoan else { throw LedgerError.protectedCategory }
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
    func openLoanEntries(filter: LedgerFilter, kind: LedgerKind?, query: String) -> [LedgerEntry] {
        let days = filter.days
        let lower = LedgerDate.key(days.lowerBound), upper = LedgerDate.key(days.upperBound)
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return openLoans.filter { loan in
            guard let due = loan.dueDay, lower <= due, due <= upper else { return false }
            return (kind == nil || loan.kind == kind) &&
                (text.isEmpty || loan.note.localizedCaseInsensitiveContains(text) ||
                 loan.loanTitle.localizedCaseInsensitiveContains(text))
        }.sorted { $0.createdAt < $1.createdAt }
    }

    func entries(filter: LedgerFilter, kind: LedgerKind? = nil, query: String = "", newestFirst: Bool = true) -> [LedgerEntry] {
        let days = filter.days
        return entries(kind: kind, categoryID: filter.categoryID, query: query,
                       from: days.lowerBound, through: days.upperBound, newestFirst: newestFirst)
    }
    func entries(month: LedgerMonth? = nil, kind: LedgerKind? = nil, categoryID: String? = nil,
                 query: String = "", from: Date? = nil, through: Date? = nil, newestFirst: Bool = true) -> [LedgerEntry] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = from.map(LedgerDate.key), upper = through.map(LedgerDate.key)
        let monthPrefix = month.map { $0.key + "-" }
        let matches = state.entries.filter { entry in
            (monthPrefix.map { entry.day.hasPrefix($0) } ?? true) && (kind == nil || entry.kind == kind) &&
            (categoryID == nil || entry.categoryID == categoryID) &&
            (lower.map { entry.day >= $0 } ?? true) && (upper.map { entry.day <= $0 } ?? true) &&
            (query.isEmpty || entry.note.localizedCaseInsensitiveContains(query) ||
             category(entry.categoryID)?.name.localizedCaseInsensitiveContains(query) == true)
        }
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
        var amounts: [String: Decimal] = [:]
        for entry in entries where entry.kind == .expense && !entry.isLoan {
            amounts[entry.categoryID, default: 0] += Decimal(entry.amount)
        }
        return categories(.expense, includeArchived: true).compactMap { category -> LedgerCategoryTotal? in
            guard let amount = amounts[category.id] else { return nil }
            return LedgerCategoryTotal(category: category, amount: amount)
        }.sorted { $0.amount == $1.amount ? $0.category.name < $1.category.name : $0.amount > $1.amount }
    }
    @discardableResult
    func setOpeningBalance(_ amount: String) -> Bool {
        perform {
            let value = try LedgerMoney.parse(amount, signed: true)
            guard value != state.openingBalance else { return }
            var next = state
            next.openingBalance = value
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
    @discardableResult
    func saveEntry(id: UUID? = nil, kind: LedgerKind, amount: String, categoryID: String, note: String, date: Date,
                   dueDate: Date? = nil, loanID: UUID? = nil) -> Bool {
        perform {
            let value = try LedgerMoney.parse(amount)
            guard let category = category(categoryID), category.kind == kind else { throw LedgerError.invalidCategory }
            if category.isArchived {
                guard let id, state.entries.contains(where: { $0.id == id && $0.categoryID == categoryID && $0.kind == kind }) else {
                    throw LedgerError.invalidCategory
                }
            }
            let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard note.count <= 300 else { throw LedgerError.invalidNote }
            let day = LedgerDate.key(date)
            guard LedgerDate.date(day) != nil else { throw LedgerError.invalidDate }
            var next = state
            if let id {
                guard let index = next.entries.firstIndex(where: { $0.id == id }) else { throw LedgerError.missingEntry }
                let current = next.entries[index]
                let edited = LedgerEntry(id: id, kind: kind, amount: value, categoryID: categoryID,
                                         note: note, day: day, createdAt: current.createdAt, dueDay: dueDate.map(LedgerDate.key), loanID: loanID)
                guard current != edited else { return }
                next.entries[index] = edited
            } else {
                let entry = LedgerEntry(kind: kind, amount: value, categoryID: categoryID, note: note, day: day, createdAt: clock(), dueDay: dueDate.map(LedgerDate.key), loanID: loanID)
                guard !next.entries.contains(where: { $0.id == entry.id }) else { throw LedgerError.unavailable }
                next.entries.append(entry)
            }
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
            deletedEntry = entry
            undoDeadline = clock().addingTimeInterval(10)
        }
    }
    @discardableResult
    func undoDeletion() -> Bool {
        guard let entry = deletedEntry, let deadline = undoDeadline, clock() < deadline else {
            clearUndo(); return false
        }
        return perform {
            var next = state
            guard !next.entries.contains(where: { $0.id == entry.id }) else { throw LedgerError.missingEntry }
            guard category(entry.categoryID)?.kind == entry.kind else { throw LedgerError.invalidCategory }
            next.entries.append(entry)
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
                    issue = "Bildirishnoma navbati to‘la. Ayrim qarz eslatmalari keyinroq rejalashtiriladi."
                } else { issue = nil }
            } catch {
                if !Task.isCancelled { issue = "Qarz eslatmasini rejalashtirib bo‘lmadi." }
            }
        }
    }
}
#endif
