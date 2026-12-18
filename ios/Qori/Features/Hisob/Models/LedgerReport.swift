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
