import Foundation

struct ReportWindow {
    let first: Date
    let last: Date
    private var calendar: Calendar { LedgerDate.calendar }
    var dayCount: Int { calendar.dateComponents([.day], from: first, to: last).day! + 1 }

    init(_ start: Date, _ end: Date) {
        first = LedgerDate.calendar.startOfDay(for: start)
        last = max(first, LedgerDate.calendar.startOfDay(for: end))
    }

    var label: String {
        let start = LedgerDate.key(first), end = LedgerDate.key(last)
        if first == last { return LedgerDate.shortLabel(start, includeYear: false) }
        if LedgerMonth(first) == LedgerMonth(last) {
            return "\(calendar.component(.day, from: first))–" + LedgerDate.shortLabel(end, includeYear: false)
        }
        return LedgerDate.shortLabel(start, includeYear: false) + " – " + LedgerDate.shortLabel(end, includeYear: false)
    }

    var title: String {
        if LedgerMonth(first).year != LedgerMonth(last).year {
            return LedgerDate.shortLabel(LedgerDate.key(first), includeYear: true) + " – " +
                LedgerDate.shortLabel(LedgerDate.key(last), includeYear: true)
        }
        let month = LedgerMonth(last)
        if LedgerMonth(first) == month {
            let from = calendar.component(.day, from: first), through = calendar.component(.day, from: last)
            let days = first == last ? "\(from)" : "\(from)–\(through)"
            return "\(days) \(LedgerMonth.names[month.month - 1].lowercased()) \(month.year)"
        }
        return label + " " + String(month.year)
    }
}

extension ReportWindow {
    static func recentPair(days: Int, through date: Date = Date()) -> (first: ReportWindow, second: ReportWindow) {
        let calendar = LedgerDate.calendar
        let today = calendar.startOfDay(for: date)
        func ago(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: -offset, to: today)! }
        return (ReportWindow(ago(2 * days - 1), ago(days)), ReportWindow(ago(days - 1), today))
    }

    func comparisonNotes(with other: ReportWindow) -> [String] {
        if first == other.first && last == other.last { return ["Ikkala davr bir xil. Farqni ko‘rish uchun sanalarni o‘zgartiring."] }
        var notes = [String]()
        let start = max(first, other.first), end = min(last, other.last)
        if start <= end {
            notes.append("\(ReportWindow(start, end).dayCount) kun ikkala davrga ham kiradi.")
        }
        if dayCount != other.dayCount {
            notes.append("Davrlar uzunligi har xil. Jami summalar taqqoslandi.")
        }
        return notes
    }
}

/// Amounts stay in tiyin. The first interval is always the baseline, irrespective of date order.
struct LedgerChange {
    let first: Decimal
    let second: Decimal
    var delta: Decimal { second - first }
    var percent: String {
        guard delta != 0 else { return "0%" }
        guard first > 0 else { return "Yangi" }
        var value = abs(delta) * 100 / first, rounded = Decimal()
        NSDecimalRound(&rounded, &value, 1, .plain)
        let digits = NSDecimalNumber(decimal: rounded).stringValue.replacingOccurrences(of: ".", with: ",")
        return (delta > 0 ? "+" : "−") + (rounded == 0 ? "<0,1" : digits) + "%"
    }

    var transition: String { LedgerMoney.text(first) + " → " + LedgerMoney.text(second) }

    func dailyAverage(firstDays: Int, secondDays: Int) -> LedgerChange {
        LedgerChange(first: first / Decimal(firstDays), second: second / Decimal(secondDays))
    }

    var needsWideTile: Bool {
        LedgerMoney.signedText(delta).count > 10 || percent.count > 10 || transition.count > 23
    }
}

struct LedgerComparison {
    struct Row: Identifiable {
        let category: LedgerCategory
        let first: [LedgerEntry]
        let second: [LedgerEntry]
        let change: LedgerChange
        var id: String { category.id }

        init(category: LedgerCategory, first: [LedgerEntry], second: [LedgerEntry]) {
            self.category = category
            self.first = first
            self.second = second
            change = LedgerChange(first: first.reduce(0) { $0 + Decimal($1.amount) },
                                  second: second.reduce(0) { $0 + Decimal($1.amount) })
        }

        // Only attribute a change to an actual recorded note. Repeated notes are grouped.
        var noteSummary: String? {
            func totals(_ rows: [LedgerEntry]) -> [String: Decimal] {
                rows.reduce(into: [:]) { amounts, entry in
                    let note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !note.isEmpty { amounts[note, default: 0] += Decimal(entry.amount) }
                }
            }
            let a = totals(first), b = totals(second)
            let changes = Set(a.keys).union(b.keys).sorted().compactMap { name -> (String, LedgerChange)? in
                let amount = LedgerChange(first: a[name] ?? 0, second: b[name] ?? 0)
                return amount.delta != 0 ? (name, amount) : nil
            }
            guard let (note, amount) = changes.max(by: { abs($0.1.delta) < abs($1.1.delta) }) else { return nil }
            if amount.first == 0 || amount.second == 0 {
                let period = amount.first == 0 ? "2-davrda" : "1-davrda"
                return "«\(note)» faqat \(period) qayd etilgan (\(LedgerMoney.text(abs(amount.delta))) so‘m)."
            }
            return "«\(note)» bo‘yicha farq \(LedgerMoney.signedText(amount.delta)) so‘m."
        }
    }

    struct Breakdown {
        let kind: LedgerKind
        let categories: [Row]
        let total: LedgerChange

        // Rows are ordered by absolute change. Show the largest move in each direction.
        var explanation: String? {
            let up = categories.first { $0.change.delta > 0 }
            let down = categories.first { $0.change.delta < 0 }
            guard up != nil || down != nil else { return nil }
            func sentence(_ row: Row) -> String {
                let delta = row.change.delta
                let verb = delta > 0 ? "oshdi" : "kamaydi"
                return "«\(row.category.name)» bo‘yicha summa \(LedgerMoney.text(abs(delta))) so‘mga \(verb)."
            }
            let drivers = total.delta < 0 ? [down, up] : [up, down]
            return drivers.compactMap { $0 }.map(sentence).joined(separator: " ")
        }

        init(kind: LedgerKind, rows: [Row]) {
            self.kind = kind
            categories = rows.filter { $0.category.kind == kind }.sorted {
                let a = abs($0.change.delta), b = abs($1.change.delta)
                return a == b ? $0.id < $1.id : a > b
            }
            total = LedgerChange(first: categories.reduce(0) { $0 + $1.change.first },
                                 second: categories.reduce(0) { $0 + $1.change.second })
        }
    }

    let income: Breakdown
    let expense: Breakdown

    @MainActor init(store: LedgerStore, first: ReportWindow, second: ReportWindow) {
        func groups(_ range: ReportWindow) -> [String: [LedgerEntry]] {
            let rows = store.entries(from: range.first, through: range.last)
            return Dictionary(grouping: rows.filter { !$0.isLoan && !$0.isPlanned }, by: \.categoryID)
        }
        let a = groups(first), b = groups(second)
        let rows = store.state.categories.compactMap { category -> Row? in
            guard a[category.id] != nil || b[category.id] != nil else { return nil }
            return Row(category: category, first: a[category.id] ?? [], second: b[category.id] ?? [])
        }
        income = Breakdown(kind: .income, rows: rows)
        expense = Breakdown(kind: .expense, rows: rows)
    }
}

struct LedgerReport {
    let current: ReportWindow
    let previous: ReportWindow?
    let rows: [LedgerEntry]
    let categories: [LedgerCategoryTotal]
    let previousCategories: [LedgerCategoryTotal]
    let totals: LedgerTotals
    let kind: LedgerKind
    var amount: Decimal { kind == .expense ? totals.expense : totals.income }
    var priorAmount: Decimal { previousCategories.reduce(0) { $0 + $1.amount } }
    var changes: [LedgerCategory] {
        let ids = Set(categories.map(\.id))
        return categories.map(\.category) + previousCategories.filter { !ids.contains($0.id) }.map(\.category)
    }

    @MainActor init(store: LedgerStore, filter: LedgerFilter, kind: LedgerKind, now: Date = Date()) {
        self.kind = kind
        let calendar = LedgerDate.calendar
        let today = calendar.startOfDay(for: now)
        let cycle = store.cycle(for: filter.paySelection)
        let entries = store.entries(filter: filter)
        let actual = entries.filter { !$0.isLoan && !$0.isPlanned }
        let bounds = filter.days
        var start = bounds.lowerBound, end = bounds.upperBound
        var prior: ReportWindow?
        var priorFilter: LedgerFilter?
        if filter.period == .all || filter.hasMultipleMonths {
            start = actual.last.flatMap { LedgerDate.date($0.day) } ?? today
            end = actual.first.flatMap { LedgerDate.date($0.day) } ?? today
        } else if let cycle, let first = LedgerDate.date(cycle.firstDay) {
            start = first
            end = cycle.lastDay ?? today
            if let index = store.payCycles.firstIndex(of: cycle), index > 0 {
                let lastCycle = store.payCycles[index - 1]
                priorFilter = LedgerFilter(categoryIDs: filter.categoryIDs, paySelection: .month(lastCycle.id))
                prior = ReportWindow(LedgerDate.date(lastCycle.firstDay)!, lastCycle.lastDay ?? first)
            }
        } else if filter.period == .month || filter.period == .year {
            let unit: Calendar.Component = filter.period == .month ? .month : .year
            prior = ReportWindow(calendar.date(byAdding: unit, value: -1, to: start)!,
                                 calendar.date(byAdding: .day, value: -1, to: start)!)
        }

        let ongoing = calendar.startOfDay(for: start) <= today && (end > now || cycle != nil && cycle?.lastDay == nil)
        if ongoing { end = today }
        let window = ReportWindow(start, end)
        current = window
        // Compare elapsed days, preserving the store's order on a shared payday.
        if filter.period != .all && !filter.hasMultipleMonths {
            if let base = prior, ongoing {
                let cap = calendar.date(byAdding: .day, value: window.dayCount - 1, to: base.first)!
                prior = ReportWindow(base.first, min(cap, base.last))
            } else if prior == nil {
                prior = ReportWindow(calendar.date(byAdding: .day, value: -window.dayCount, to: window.first)!,
                                     calendar.date(byAdding: .day, value: -1, to: window.first)!)
            }
        }
        previous = prior
        let through = LedgerDate.key(window.last)
        totals = LedgerTotals(entries.filter { $0.day <= through })
        rows = actual.filter { $0.kind == kind && $0.day <= through }
        let previousRows: [LedgerEntry]
        if let prior {
            let query = priorFilter ?? LedgerFilter(period: .range, start: prior.first, end: prior.last, categoryIDs: filter.categoryIDs)
            let until = LedgerDate.key(prior.last)
            previousRows = store.entries(filter: query, kind: kind).filter { !$0.isLoan && !$0.isPlanned && $0.day <= until }
        } else {
            previousRows = []
        }
        categories = store.categoryTotals(for: kind, entries: rows)
        previousCategories = store.categoryTotals(for: kind, entries: previousRows)
    }

    static func change(_ amount: Decimal, from previous: Decimal) -> String {
        // A percentage is undefined with a zero baseline. Show the monetary difference.
        guard previous > 0 else { return LedgerMoney.compact(amount, signed: true).label }
        guard amount != previous else { return "0%" }
        var delta = abs(amount - previous) * 100 / previous, rounded = Decimal()
        NSDecimalRound(&rounded, &delta, 0, .plain)
        return (amount > previous ? "+" : "−") + (rounded == 0 ? "<1" : NSDecimalNumber(decimal: rounded).stringValue) + "%"
    }
}
