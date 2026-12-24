import Foundation

enum LedgerKind: String, Codable, CaseIterable, Identifiable {
    case expense, income
    var id: String { rawValue }
    var opposite: Self { self == .income ? .expense : .income }
    var loanCategoryID: String { rawValue + ".loan" }
    var title: String { self == .income ? "Kirim" : "Chiqim" }
}

struct LedgerCategory: Codable, Identifiable, Equatable {
    static let salaryID = "income.salary"
    var id: String
    var name: String
    var kind: LedgerKind
    var symbol: String
    var isArchived = false
    var isLoan: Bool { id == kind.loanCategoryID }
    var displayName: String { name + (!isLoan && name.localizedCaseInsensitiveCompare("Qarz") == .orderedSame ? " · Oddiy kategoriya" : "") + (isArchived ? " · Arxivlangan" : "") }
    var isFallback: Bool { id == kind.rawValue + ".other" }

    init(id: String, name: String, kind: LedgerKind, symbol: String, isArchived: Bool = false) {
        self.id = id; self.name = name; self.kind = kind; self.symbol = symbol; self.isArchived = isArchived
    }
    private enum CodingKeys: String, CodingKey { case id, name, kind, symbol, isArchived }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        kind = try values.decode(LedgerKind.self, forKey: .kind)
        symbol = try values.decode(String.self, forKey: .symbol)
        isArchived = try values.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
    }
    static let loanCategories = LedgerKind.allCases.map {
        LedgerCategory(id: $0.loanCategoryID, name: "Qarz", kind: $0, symbol: "arrow.left.arrow.right")
    }
    static let defaults: [LedgerCategory] = [
        .init(id: "expense.food", name: "Ovqat", kind: .expense, symbol: "fork.knife"),
        .init(id: "expense.transport", name: "Transport", kind: .expense, symbol: "bus"),
        .init(id: "expense.home", name: "Uy", kind: .expense, symbol: "house"),
        .init(id: "expense.health", name: "Sog‘liq", kind: .expense, symbol: "cross.case"),
        .init(id: "expense.shopping", name: "Xarid", kind: .expense, symbol: "bag"),
        .init(id: "expense.other", name: "Boshqa", kind: .expense, symbol: "ellipsis.circle"),
        .init(id: salaryID, name: "Oylik", kind: .income, symbol: "creditcard"),
        .init(id: "income.extra", name: "Qo‘shimcha daromad", kind: .income, symbol: "briefcase"),
        .init(id: "income.gift", name: "Sovg‘a", kind: .income, symbol: "gift"),
        .init(id: "income.other", name: "Boshqa", kind: .income, symbol: "plus.circle")
    ] + loanCategories
}

struct LedgerEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var kind: LedgerKind
    var amount: Int64 // Tiyin; never floating point.
    var categoryID: String
    var note: String
    var day: String // Date-only, never shifted by a timezone change.
    var createdAt: Date
    var dueDay: String?
    var fromVoice: Bool?
    var loanID: UUID? // Repayments point to the original loan entry.
    var salaryMonth: String?
    var status: Status?
    enum Status: String, Codable { case planned }
    var isPlanned: Bool { status == .planned }
    var payMonth: String? {
        guard kind == .income, categoryID == LedgerCategory.salaryID else { return nil }
        return salaryMonth ?? String(day.prefix(7))
    }
    var isLoan: Bool { categoryID == kind.loanCategoryID }
    var loanTitle: String {
        if loanID != nil { return kind == .income ? "Qarz qaytdi" : "Qarzni qaytardim" }
        return kind == .income ? "Qarz oldim" : "Qarz berdim"
    }
}

/// One capture owns one original file and one editable proposal, even for itemized speech.
struct LedgerVoiceFields: Codable, Equatable {
    var kind = LedgerKind.expense
    var amount = ""
    var categoryID = ""
    var note = ""
    var day: String
}

struct LedgerVoiceAnalysis: Codable, Equatable {
    struct Item: Codable, Equatable {
        var label: String
        var amount: String? // Decimal so‘m. Unknown amounts stay empty for review.
        var kind: LedgerKind?
        var categoryID: String?
    }
    var transcript: String
    var items: [Item]

    func proposal(day: String) -> LedgerVoiceFields {
        var fields = LedgerVoiceFields(day: day)
        let kinds = Set(items.compactMap(\.kind))
        if let first = items.first?.kind { fields.kind = first }
        let amounts = items.map { $0.amount.flatMap { try? LedgerMoney.parse($0) } }
        if !items.isEmpty, kinds.count == 1, items.allSatisfy({ $0.kind != nil }),
           amounts.allSatisfy({ $0 != nil }) {
            let total = amounts.compactMap { $0 }.reduce(Decimal.zero) { $0 + Decimal($1) }
            if total <= Decimal(LedgerMoney.maximum) { fields.amount = LedgerMoney.text(total) }
        }
        let category = items.first?.categoryID
        if let category, items.allSatisfy({ $0.categoryID == category && $0.kind == fields.kind }) {
            fields.categoryID = category
        }
        fields.note = zip(items, amounts).map { item, amount in
            let direction = kinds.count > 1 ? item.kind.map { $0.title + " · " } ?? "" : ""
            return direction + item.label + (amount.map { " — " + LedgerMoney.text(Decimal($0)) + " so‘m" } ?? "")
        }.joined(separator: "\n")
        if fields.note.isEmpty { fields.note = transcript }
        return fields
    }
}

enum LedgerVoiceMode: String, Codable, CaseIterable {
    case automatic, recordOnly
}

struct LedgerVoiceDraft: Identifiable, Codable, Equatable {
    let id: UUID
    let createdAt: Date
    let day: String
    var captureMode: LedgerVoiceMode?
    var effectiveCaptureMode: LedgerVoiceMode { captureMode ?? .automatic }
    var analysis: LedgerVoiceAnalysis?
    var edits: LedgerVoiceFields?
    var fields: LedgerVoiceFields {
        return edits ?? analysis?.proposal(day: day) ?? .init(day: day)
    }
    var title: String {
        if let editedNote = edits?.note, !editedNote.isEmpty { return editedNote }
        let labels = analysis?.items.map(\.label) ?? []
        return labels.isEmpty ? "Ovozli yozuv" : labels.joined(separator: " va ")
    }

    mutating func receive(_ result: LedgerVoiceAnalysis) {
        let before = analysis?.proposal(day: day) ?? .init(day: day)
        analysis = result
        guard var edited = edits else { return }
        let proposal = result.proposal(day: day)
        if edited.kind == before.kind {
            edited.kind = proposal.kind
            if edited.categoryID == before.categoryID { edited.categoryID = proposal.categoryID }
        }
        if edited.amount == before.amount { edited.amount = proposal.amount }
        if edited.note == before.note { edited.note = proposal.note }
        edits = edited
    }
}

struct LedgerState: Codable, Equatable {
    var voiceDrafts: [LedgerVoiceDraft]?
    var version = 2
    var openingBalance: Int64 = 0
    var entries: [LedgerEntry] = []
    var categories = LedgerCategory.defaults
    var defaultExpenseCategoryID: String?
    var defaultIncomeCategoryID: String?
    var periodMode: LedgerPeriodMode?
}

enum LedgerPeriodMode: String, Codable, CaseIterable {
    case calendar, salary

    var title: String { self == .calendar ? "Kalendar oyi" : "Oylikdan oylikkacha" }
    var detail: String {
        self == .calendar ? "Hisob davri har oyning 1-kunida boshlanadi." : "Davr shu oy uchun birinchi oylik tushgan kuni boshlanadi. Keyingi qismlar ham shu davrga qo‘shiladi."
    }
}

// Entries are appended in recording order. The offset breaks ties on a transaction day.
struct LedgerPosition: Comparable {
    let day: String
    let offset: Int

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.day, lhs.offset) < (rhs.day, rhs.offset)
    }
}

struct LedgerPayCycle: Equatable, Identifiable {
    let id: String // The salary month the user selected.
    let start: LedgerPosition
    let nextStart: LedgerPosition?
    let lastDay: Date?
    var firstDay: String { start.day }
    var dateCaption: String {
        guard let end = lastDay else { return LedgerDate.label(firstDay) + "dan boshlab" }
        let last = LedgerDate.key(end)
        if firstDay == last { return LedgerDate.label(firstDay) }
        return LedgerDate.shortLabel(firstDay, includeYear: firstDay.prefix(4) != last.prefix(4))
            + " – " + LedgerDate.shortLabel(last, includeYear: true)
    }
    var displayTitle: String {
        guard let date = LedgerDate.date(id + "-01") else { return id }
        let month = LedgerMonth(date)
        let name = LedgerMonth.names[month.month - 1] + " oyligi"
        return firstDay.prefix(4) == id.prefix(4) ? name : name + " · " + String(month.year)
    }
    var title: String {
        guard let date = LedgerDate.date(id + "-01") else { return id }
        let month = LedgerMonth(date)
        return "\(LedgerMonth.names[month.month - 1]) oyligi · \(month.year)"
    }
}

enum LedgerPaySelection: Hashable {
    case current, month(String), months(Set<String>)

    var multipleMonths: Set<String>? {
        if case .months(let ids) = self { return ids }
        return nil
    }
}

struct LedgerTotals {
    var planned: Decimal = 0
    var income: Decimal = 0
    var expense: Decimal = 0
    var loanIn: Decimal = 0
    var loanOut: Decimal = 0
    var hasLoanTransactions: Bool { loanIn > 0 || loanOut > 0 }
    var loanDifference: Decimal { loanIn - loanOut }
    var difference: Decimal { income - expense + loanDifference }

    init(_ entries: [LedgerEntry] = []) {
        for entry in entries {
            if entry.isPlanned { planned += Decimal(entry.amount) }
            else if entry.isLoan {
                if entry.kind == .income { loanIn += Decimal(entry.amount) }
                else { loanOut += Decimal(entry.amount) }
            } else if entry.kind == .income { income += Decimal(entry.amount) }
            else { expense += Decimal(entry.amount) }
        }
    }
}

struct LedgerCategoryTotal: Identifiable {
    let category: LedgerCategory
    let amount: Decimal
    var id: String { category.id }
}

struct LedgerExpenseSlice: Identifiable {
    let categoryID: String
    let start: Double
    let end: Double
    var id: String { categoryID }
    static func make(_ categories: [LedgerCategoryTotal]) -> [LedgerExpenseSlice] {
        let positive = categories.filter { $0.amount > 0 }
        let total = positive.reduce(Decimal(0)) { $0 + $1.amount }
        guard total > 0 else { return [] }
        var running = Decimal(0)
        return positive.map { item in
            let start = NSDecimalNumber(decimal: running / total).doubleValue
            running += item.amount
            return LedgerExpenseSlice(categoryID: item.id, start: start,
                                      end: NSDecimalNumber(decimal: running / total).doubleValue)
        }
    }
}

struct LedgerMonth: Equatable, Hashable {
    let year: Int
    let month: Int
    init(year: Int, month: Int) { self.year = year; self.month = month }
    init(_ date: Date = Date()) {
        let parts = LedgerDate.calendar.dateComponents([.year, .month], from: date)
        year = parts.year!; month = parts.month!
    }
    var key: String { String(format: "%04d-%02d", year, month) }
    var title: String { "\(Self.names[month - 1]) \(year)" }
    static let names = ["Yanvar", "Fevral", "Mart", "Aprel", "May", "Iyun", "Iyul", "Avgust", "Sentabr", "Oktabr", "Noyabr", "Dekabr"]
    /// Nonpositive slots pad the first week without reusing any day number as a cell ID.
    var mondayFirstGrid: (first: Date, slots: ClosedRange<Int>) {
        let calendar = LedgerDate.calendar
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
        let padding = (calendar.component(.weekday, from: first) + 5) % 7
        let count = calendar.range(of: .day, in: .month, for: first)!.count
        return (first, (1 - padding)...count)
    }

    func shifted(by value: Int) -> LedgerMonth {
        let index = min(9999 * 12 + 11, max(1900 * 12, year * 12 + month - 1 + value))
        return LedgerMonth(year: index / 12, month: index % 12 + 1)
    }
    func contains(_ day: String) -> Bool { day.hasPrefix(key + "-") }
}

enum LedgerPeriod: String, CaseIterable {
    case year = "Yil", month = "Oy", day = "Aniq kun", range = "Oraliq", all = "Barcha davrlar"

    private var scope: String {
        switch self {
        case .year: return "Yil"
        case .month: return "Oy"
        case .day: return "Kun"
        case .range, .all: return "Davr"
        }
    }
    var differenceTitle: String { "Qoldiqdagi o‘zgarish" }
    var reportTitle: String { scope + " hisoboti" }
}

enum LedgerLoanState: String, CaseIterable {
    case open = "Ochiq"
    case partial = "Qisman yopilgan"
    case closed = "Yopilgan"

    init(amount: Int64, remaining: Int64) {
        if remaining == 0 { self = .closed }
        else if remaining < amount { self = .partial }
        else { self = .open }
    }
}

struct LedgerFilter {
    var period: LedgerPeriod = .month
    var start = Date()
    var end = Date()
    var categoryIDs: Set<String> = []
    var paySelection: LedgerPaySelection?
    var calendarMonthIDs: Set<String> = []

    var hasMultipleMonths: Bool { paySelection?.multipleMonths != nil || calendarMonthIDs.count > 1 }

    var showsRecentEntries: Bool { paySelection != nil || (period == .month && LedgerMonth(start) == LedgerMonth()) }
    var differenceTitle: String { period.differenceTitle }
    var reportTitle: String { paySelection == nil && !hasMultipleMonths ? period.reportTitle : "Davr hisoboti" }

    var reportPeriodTitle: String {
        guard paySelection == nil, period == .range else { return title }
        let first = LedgerDate.key(start), last = LedgerDate.key(end)
        let through = LedgerDate.shortLabel(last, includeYear: true)
        if first == last { return through }
        if first.prefix(7) == last.prefix(7) {
            let day = LedgerDate.calendar.component(.day, from: start)
            return "\(day)–" + through.replacingOccurrences(of: "-", with: " ")
        }
        return LedgerDate.shortLabel(first, includeYear: first.prefix(4) != last.prefix(4)) + " – " + through
    }

    var title: String {
        if hasMultipleMonths { return "\(paySelection?.multipleMonths?.count ?? calendarMonthIDs.count) ta oylik tanlangan" }
        let month = LedgerMonth(start)
        switch period {
        case .all: return period.rawValue
        case .year: return String(month.year)
        case .month: return month.title
        case .day: return LedgerDate.label(LedgerDate.key(start))
        case .range:
            let lastMonth = LedgerMonth(end)
            let first = LedgerDate.key(start), last = LedgerDate.key(end)
            if first == last { return LedgerDate.label(first) }
            if month.year != lastMonth.year { return LedgerDate.label(first) + " – " + LedgerDate.label(last) }
            let from = month == lastMonth ? String(LedgerDate.calendar.component(.day, from: start))
                : LedgerDate.label(first, includeYear: false)
            return "\(month.year)-yil " + from + "–" + LedgerDate.label(last, includeYear: false)
        }
    }

    var days: ClosedRange<Date> {
        let calendar = LedgerDate.calendar
        let day = calendar.startOfDay(for: start)
        switch period {
        case .all: return LedgerDate.date("1900-01-01")!...LedgerDate.date("9999-12-31")!
        case .day: return day...day
        case .range: return day...max(day, calendar.startOfDay(for: end))
        case .year, .month:
            let interval = calendar.dateInterval(of: period == .year ? .year : .month, for: day)!
            return interval.start...calendar.date(byAdding: .day, value: -1, to: interval.end)!
        }
    }

    mutating func shift(by value: Int) {
        let component: Calendar.Component
        switch period {
        case .month: component = .month
        case .year: component = .year
        case .day: component = .day
        case .range, .all: return
        }
        if let date = LedgerDate.calendar.date(byAdding: component, value: value, to: start),
           (1900...9999).contains(LedgerMonth(date).year) { start = date }
    }
}

enum LedgerDate {
    static var calendar: Calendar { Calendar(identifier: .gregorian) }
    static func key(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
    static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-")
        guard parts.count == 3, let year = Int(parts[0]), (1900...9999).contains(year),
              let month = Int(parts[1]), let day = Int(parts[2]),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)),
              self.key(date) == key else { return nil }
        return date
    }
    static func shortLabel(_ day: String, includeYear: Bool) -> String {
        guard let date = date(day) else { return day }
        let parts = calendar.dateComponents([.day, .month, .year], from: date)
        let names = ["yan", "fev", "mar", "apr", "may", "iyun", "iyul", "avg", "sen", "okt", "noy", "dek"]
        let text = "\(parts.day!)-\(names[parts.month! - 1])"
        return includeYear ? text + " " + String(parts.year!) : text
    }
    static func label(_ day: String, includeYear: Bool = true) -> String {
        guard let date = date(day) else { return day }
        let parts = calendar.dateComponents([.day, .month, .year], from: date)
        let short = "\(parts.day!)-\(LedgerMonth.names[parts.month! - 1].lowercased())"
        return includeYear ? "\(parts.year!)-yil \(short)" : short
    }
}

enum LedgerError: LocalizedError {
    case invalidLoan, invalidAmount, invalidCategory, invalidDate, invalidNote, duplicateCategory, unavailable, missingEntry, protectedCategory
    var errorDescription: String? {
        switch self {
        case .invalidLoan: return "To‘lov qarz qoldig‘idan oshmasligi va sanasi qarz olingan yoki berilgan kundan oldin bo‘lmasligi kerak. Qarzni o‘chirish uchun avval unga tegishli to‘lovlarni o‘chiring."
        case .invalidAmount: return "Summani so‘mda, verguldan keyin ko‘pi bilan ikki raqam bilan kiriting. Kirim va chiqim 0,01 dan 999 999 999 999,99 so‘mgacha bo‘lishi mumkin."
        case .invalidCategory: return "Kirim yoki chiqimga mos kategoriya tanlang."
        case .protectedCategory: return "Bu doimiy kategoriyani o‘chirib bo‘lmaydi."
        case .invalidDate: return "Sanani tekshiring."
        case .invalidNote: return "Izoh 300 belgidan oshmasin."
        case .duplicateCategory: return "Kategoriya uchun 1–30 belgidan iborat nom kiriting. Shu turdagi kategoriyalarning nomi har xil bo‘lishi kerak."
        case .unavailable: return "Hisob yozuvlarini ochib bo‘lmadi. Ilovani qayta ochib ko‘ring."
        case .missingEntry: return "Yozuv topilmadi. Yozuvlar tarixini qayta oching."
        }
    }
}

enum LedgerAmountUnit: String, CaseIterable, Identifiable {
    case som, thousand, million
    var id: String { rawValue }
    var title: String {
        switch self { case .som: return "So‘m"; case .thousand: return "Ming"; case .million: return "Million" }
    }
    var suffix: String { self == .som ? "so‘m" : title.lowercased() + " so‘m" }
    var fractionalDigits: Int {
        switch self { case .som: return 2; case .thousand: return 5; case .million: return 8 }
    }
    var minorFactor: Int64 {
        switch self { case .som: return 100; case .thousand: return 100_000; case .million: return 100_000_000 }
    }
}

struct LedgerMoneyDisplay {
    let number: String
    let suffix: String
    var label: String { number + " " + suffix }
}

enum LedgerMoney {
    // Summary only: round for scanning, with ≈ whenever the exact value differs.
    // Ledger amounts and entry fields continue to use the exact formatter.
    static func compact(_ minor: Decimal, signed: Bool = false) -> LedgerMoneyDisplay {
        let factors: [Decimal] = [100, 100_000, 100_000_000, 100_000_000_000]
        let suffixes = ["so‘m", "ming", "mln", "mlrd"]
        var index = 0
        while index < factors.count - 1 && abs(minor) >= factors[index + 1] { index += 1 }
        var rounded = Decimal()
        while true {
            var scaled = minor / factors[index]
            NSDecimalRound(&rounded, &scaled, 2, .plain)
            if abs(rounded) >= 1000 && index < factors.count - 1 { index += 1 }
            else { break }
        }
        let approximate = rounded * factors[index] != minor
        let number = signed ? signedText(rounded * 100) : text(rounded * 100)
        return LedgerMoneyDisplay(number: (approximate ? "≈ " : "") + number, suffix: suffixes[index])
    }

    static let maximum: Int64 = 99_999_999_999_999
    static func parse(_ input: String, signed: Bool = false, unit: LedgerAmountUnit = .som) throws -> Int64 {
        var text = input.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00a0}", with: "").replacingOccurrences(of: "\u{202f}", with: "")
            .replacingOccurrences(of: ",", with: ".")
        let negative = text.hasPrefix("-") || text.hasPrefix("−")
        if negative { guard signed else { throw LedgerError.invalidAmount }; text.removeFirst() }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), !parts[0].isEmpty,
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              parts[0].count <= 12, let whole = Int64(parts[0]) else { throw LedgerError.invalidAmount }
        let fraction = parts.count == 2 ? String(parts[1]) : ""
        guard fraction.count <= unit.fractionalDigits else { throw LedgerError.invalidAmount }
        let minor = Int64(fraction.padding(toLength: unit.fractionalDigits, withPad: "0", startingAt: 0)) ?? 0
        guard whole <= maximum / unit.minorFactor else { throw LedgerError.invalidAmount }
        let value = whole * unit.minorFactor + minor
        guard value <= maximum, signed || value > 0 else { throw LedgerError.invalidAmount }
        return negative ? -value : value
    }
    static func signedText(_ minor: Decimal) -> String {
        let sign = minor > 0 ? "+" : (minor < 0 ? "−" : "")
        return sign + text(abs(minor))
    }

    static func text(_ minor: Decimal, unit: LedgerAmountUnit = .som) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = " "
        formatter.decimalSeparator = ","
        formatter.maximumFractionDigits = unit.fractionalDigits
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSDecimalNumber(decimal: minor / Decimal(unit.minorFactor))) ?? "0"
    }
    // Preserve the fractional draft (including a trailing comma) while grouping whole digits.
    static func groupedInput(_ input: String, signed: Bool = false) -> String {
        var raw = input.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00a0}", with: "").replacingOccurrences(of: "\u{202f}", with: "")
            .replacingOccurrences(of: ".", with: ",")
        let negative = signed && (raw.hasPrefix("-") || raw.hasPrefix("−"))
        if negative { raw.removeFirst() }
        let parts = raw.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count <= 2, parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return input }
        let digits = Array(parts[0])
        let whole = digits.enumerated().map { index, digit in
            (index > 0 && (digits.count - index) % 3 == 0 ? " " : "") + String(digit)
        }.joined()
        return (negative ? "-" : "") + whole + (parts.count == 2 ? "," + parts[1] : "")
    }
    static func input(_ minor: Int64) -> String {
        NSDecimalNumber(decimal: Decimal(minor) / 100).stringValue
    }
}
