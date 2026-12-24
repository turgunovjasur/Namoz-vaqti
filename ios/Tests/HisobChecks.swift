import Foundation

@main struct HisobChecks {
    @MainActor static func checkVoiceDrafts(directory: URL) throws {
        let store = LedgerStore(directory: directory)
        let first = UUID(), second = UUID()
        let audio = Data([1, 2, 3])
        try FileManager.default.createDirectory(at: store.voiceFile(first).deletingLastPathComponent(), withIntermediateDirectories: true)
        for id in [first, second] {
            try audio.write(to: store.voiceFile(id))
            try store.registerRecording(id)
        }
        let parsed = LedgerVoiceAnalysis(transcript: "Somsaga 20 ming, taksiga 15 ming berdim.", items: [
            .init(label: "Somsa", amount: "20000", kind: .expense, categoryID: "expense.food"),
            .init(label: "Taksi", amount: "15000", kind: .expense, categoryID: "expense.transport")
        ])
        try store.updateVoiceDraft(first) { $0.receive(parsed) }
        let reopened = LedgerStore(directory: directory)
        let draft = reopened.voiceDrafts.first { $0.id == first }!
        precondition(reopened.voiceDrafts.count == 2 && reopened.totals().expense == 0)
        let bytes = try Data(contentsOf: reopened.voiceFile(first))
        precondition(bytes == audio && draft.analysis == parsed)
        precondition(draft.fields.amount == "35 000" && draft.fields.categoryID.isEmpty)
        precondition(draft.fields.note == "Somsa — 20 000 so‘m\nTaksi — 15 000 so‘m")
        do { try reopened.finishVoiceDraft(first, confirm: true); preconditionFailure("Missing category must keep the original") }
        catch LedgerError.invalidCategory {}
        let longNote = draft.fields.note + String(repeating: " (tuzatish)", count: 32)
        try reopened.updateVoiceDraft(first) {
            var fields = $0.fields
            fields.amount = "34000"
            fields.note = longNote
            fields.categoryID = "expense.other"
            $0.edits = fields
        }
        try reopened.finishVoiceDraft(first, confirm: true)
        do { try reopened.finishVoiceDraft(first, confirm: true); preconditionFailure("Duplicate confirmation") }
        catch LedgerError.missingEntry {}
        let confirmed = LedgerStore(directory: directory)
        precondition(confirmed.state.entries.count == 1 && confirmed.totals().expense == 3_400_000)
        precondition(confirmed.state.entries[0].note == longNote && confirmed.voiceDrafts.map(\.id) == [second])
        precondition(!FileManager.default.fileExists(atPath: confirmed.voiceFile(first).path))
        var ambiguous = parsed
        ambiguous.items[1].amount = nil
        precondition(ambiguous.proposal(day: draft.day).amount.isEmpty && ambiguous.proposal(day: draft.day).note.contains("Taksi"))
        ambiguous.items[1].amount = "15000"
        ambiguous.items[1].kind = .income
        precondition(ambiguous.proposal(day: draft.day).amount.isEmpty)
        try confirmed.updateVoiceDraft(second) {
            var fields = $0.fields
            fields.amount = "123"
            $0.edits = fields
            $0.receive(parsed)
        }
        precondition(confirmed.voiceDrafts[0].fields.amount == "123" && confirmed.voiceDrafts[0].fields.note == draft.fields.note)
        try confirmed.finishVoiceDraft(second, confirm: false)
        precondition(confirmed.voiceDrafts.isEmpty && confirmed.state.entries.count == 1)
    }

    @MainActor static func checkVoiceBatch(directory: URL) throws {
        let legacy = Data(#"{"id":"00000000-0000-0000-0000-000000000001","createdAt":0,"day":"2026-12-01"}"#.utf8)
        let oldDraft = try JSONDecoder().decode(LedgerVoiceDraft.self, from: legacy)
        precondition(oldDraft.captureMode == nil && oldDraft.effectiveCaptureMode == .automatic)

        let initial = LedgerStore(directory: directory)
        let first = UUID(), second = UUID(), unselected = UUID()
        let audio = Data([4, 5, 6])
        let files = FileManager.default
        let ledgerFile = directory.appendingPathComponent("ledger.json")
        try files.createDirectory(at: initial.voiceFile(first).deletingLastPathComponent(), withIntermediateDirectories: true)
        for id in [first, second, unselected] {
            try audio.write(to: initial.voiceFile(id))
            if id == second { try initial.registerRecording(id, mode: .recordOnly) }
            else { try initial.registerRecording(id) }
        }
        let ledger = LedgerStore(directory: directory)
        precondition(ledger.voiceDrafts.map(\.captureMode) == [.automatic, .recordOnly, .automatic])
        let ids: Set<UUID> = [second, first]
        for id in ids {
            try ledger.updateVoiceDraft(id) { draft in
                draft.edits = LedgerVoiceFields(amount: id == first ? "50" : "0", categoryID: "expense.food", day: draft.day)
            }
        }
        precondition(ledger.canConfirmVoiceDraft(ledger.voiceDrafts.first { $0.id == first }!))
        precondition(!ledger.canConfirmVoiceDraft(ledger.voiceDrafts.first { $0.id == second }!))
        let before = try Data(contentsOf: ledgerFile)
        do { try ledger.confirmVoiceDrafts(ids); preconditionFailure("An invalid amount must reject the entire selection") }
        catch LedgerError.invalidAmount {}
        do { try ledger.confirmVoiceDrafts([UUID(), first]); preconditionFailure("A missing selection must reject valid peers") }
        catch LedgerError.missingEntry {}
        let after = try Data(contentsOf: ledgerFile)
        precondition(after == before && ledger.state.entries.isEmpty && ledger.voiceDrafts.count == 3)
        for id in ids {
            let bytes = try Data(contentsOf: ledger.voiceFile(id))
            precondition(bytes == audio)
        }

        try ledger.updateVoiceDraft(second) { $0.edits?.amount = "25" }
        let ready = ledger.state
        let durable = try Data(contentsOf: ledgerFile)
        try files.removeItem(at: ledgerFile)
        try files.createDirectory(at: ledgerFile, withIntermediateDirectories: false)
        do { try ledger.confirmVoiceDrafts(ids); preconditionFailure("Failed write cannot consume the recordings") }
        catch { precondition(ledger.state == ready && ids.allSatisfy { files.fileExists(atPath: ledger.voiceFile($0).path) }) }
        try files.removeItem(at: ledgerFile)
        try durable.write(to: ledgerFile)

        try ledger.confirmVoiceDrafts(ids)
        do { try ledger.confirmVoiceDrafts(ids); preconditionFailure("Batch retry must not duplicate entries") }
        catch LedgerError.missingEntry {}
        let restored = LedgerStore(directory: directory)
        precondition(restored.state.entries.map(\.id) == [first, second] && restored.totals().expense == 7_500)
        precondition(restored.voiceDrafts.map(\.id) == [unselected] && files.fileExists(atPath: restored.voiceFile(unselected).path))
        precondition(ids.allSatisfy { !files.fileExists(atPath: restored.voiceFile($0).path) })
    }

    @MainActor static func checkPlannedExpenses(directory: URL) {
        let today = LedgerDate.date("2026-12-03")!
        let later = LedgerDate.date("2026-12-23")!
        let store = LedgerStore(directory: directory, clock: { today })
        precondition(store.setOpeningBalance("0", periodMode: .salary))
        precondition(store.saveEntry(kind: .income, amount: "10000000", categoryID: LedgerCategory.salaryID,
                                     note: "", date: today))
        for (title, amount) in [("Avtokredit", "6000000"), ("Kommunal", "1500000")] {
            precondition(store.saveEntry(kind: .expense, amount: amount, categoryID: "expense.other",
                                         note: title, date: later, isPlanned: true))
        }
        let paidID = store.state.entries[1].id
        let ledger = LedgerStore(directory: directory, clock: { today })
        let filter = ledger.defaultFilter
        let entries = ledger.historyEntries(filter: filter)
        precondition(entries.count == 3 && LedgerTotals(entries).planned == 750_000_000)
        precondition(ledger.closingBalance(for: filter).amount == 1_000_000_000)
        precondition(ledger.expenseCategories(entries: entries).isEmpty)
        precondition(!ledger.confirmPlanned(paidID, amount: "6000000", date: later, categoryID: "expense.transport", note: "Avtokredit"))
        precondition(ledger.confirmPlanned(paidID, amount: "6000000", date: today, categoryID: "expense.transport", note: "Kredit to‘lovi"))
        precondition(!ledger.confirmPlanned(paidID, amount: "6000000", date: today, categoryID: "expense.transport", note: "Kredit to‘lovi"))
        let confirmed = ledger.historyEntries(filter: filter).filter { $0.id == paidID }
        precondition(confirmed.count == 1 && confirmed[0].status == nil && confirmed[0].day == LedgerDate.key(today))
        precondition(confirmed[0].categoryID == "expense.transport" && confirmed[0].note == "Kredit to‘lovi")
        let after = LedgerTotals(ledger.entries(filter: filter))
        precondition(after.expense == 600_000_000 && after.planned == 150_000_000)
        precondition(ledger.closingBalance(for: filter).amount - after.planned == 250_000_000)
        let nextPay = LedgerDate.date("2027-01-02")!
        let reopened = LedgerStore(directory: directory, clock: { nextPay })
        precondition(reopened.saveEntry(kind: .income, amount: "1", categoryID: LedgerCategory.salaryID,
                                        note: "", date: nextPay))
        let overdue = reopened.historyEntries(filter: reopened.defaultFilter).filter(\.isPlanned)
        precondition(overdue.map(\.note) == ["Kommunal"])
        precondition(reopened.confirmPlanned(overdue[0].id, amount: "1300000", date: nextPay, categoryID: overdue[0].categoryID, note: overdue[0].note))
        precondition(reopened.totals().planned == 0 && reopened.totals().expense == 730_000_000)
    }

    @MainActor static func checkPayCycles(directory: URL) {
        func date(_ day: String) -> Date { LedgerDate.date(day)! }
        var now = date("2026-12-03")
        let store = LedgerStore(directory: directory, clock: { now })
        func add(_ kind: LedgerKind, _ amount: String, _ day: String, month: String? = nil) {
            let category = kind == .income ? LedgerCategory.salaryID : "expense.food"
            precondition(store.saveEntry(kind: kind, amount: amount, categoryID: category, note: "",
                                         date: date(day), salaryMonth: month))
        }
        precondition(store.periodMode == .calendar)
        add(.income, "10000000", "2026-11-05")
        add(.expense, "8000000", "2026-11-20")
        add(.expense, "1000000", "2026-12-03")
        precondition(store.setOpeningBalance("0", periodMode: .salary))
        precondition(store.cycle(for: .current)?.id == "2026-11")
        let december = LedgerFilter(start: date("2026-12-01"))
        add(.income, "4000000", "2026-12-05", month: "2026-12")
        let firstPayment = store.state.entries.last!
        add(.expense, "2000000", "2026-12-08")
        add(.income, "3000000", "2026-12-12", month: "2026-12")
        add(.income, "3000000", "2026-12-20", month: "2026-12")
        add(.expense, "5000000", "2026-12-25")
        precondition(store.cycle(for: .current)?.id == "2026-11", "Future payments must not start a cycle early")
        now = date("2026-12-25")
        let salary = store.defaultFilter
        let payTotals = LedgerTotals(store.entries(filter: salary))
        precondition(store.payCycles.count == 2 && store.cycle(for: .current)?.firstDay == "2026-12-05")
        precondition(payTotals.income == 1_000_000_000 && payTotals.expense == 700_000_000)
        precondition(LedgerTotals(store.entries(filter: december)).difference == 200_000_000)
        precondition(store.closingBalance(for: salary).amount == 400_000_000)
        precondition(store.closingBalance(for: december).amount == 400_000_000)
        precondition(store.deleteEntry(firstPayment.id) && store.cycle(for: .current)?.firstDay == "2026-12-12")
        precondition(store.undoDeletion() && store.cycle(for: .current)?.firstDay == "2026-12-05")
        add(.expense, "2000000", "2027-01-02")
        let january = store.adjacentSalaryOverviewMonth(from: salary, step: 1)!
        precondition(january.paySelection == nil && january.title == "Yanvar 2027")
        precondition(LedgerTotals(store.entries(filter: january)).expense == 200_000_000)
        precondition(store.adjacentSalaryOverviewMonth(from: january, step: -1)?.paySelection == .current)
        precondition(store.adjacentSalaryOverviewMonth(from: january, step: 1) == nil)
        add(.expense, "10000", "2026-08-25")
        let november = store.adjacentSalaryOverviewMonth(from: salary, step: -1)!
        precondition(november.paySelection == .month("2026-11"))
        let august = store.adjacentSalaryOverviewMonth(from: november, step: -1)!
        precondition(august.title == "Avgust 2026" && august.paySelection == nil)
        precondition(store.adjacentSalaryOverviewMonth(from: august, step: 1)?.paySelection == november.paySelection)
        now = date("2027-01-02")
        add(.income, "100000", "2027-01-02", month: "2026-12")
        precondition(store.payCycles.count == 2 && store.cycle(for: .current)?.id == "2026-12")
        add(.income, "4000000", "2027-01-05", month: "2027-01")
        now = date("2027-01-05")
        precondition(store.cycle(for: .current)?.id == "2027-01")
        let previous = LedgerFilter(paySelection: .month("2026-12"))
        let separatedMonths = LedgerFilter(paySelection: .months(["2026-11", "2027-01"]))
        let combined = store.entries(filter: separatedMonths)
        let novemberEntries = store.entries(filter: LedgerFilter(paySelection: .month("2026-11")))
        let januaryEntries = store.entries(filter: LedgerFilter(paySelection: .month("2027-01")))
        precondition(Set(combined.map(\.id)) == Set((novemberEntries + januaryEntries).map(\.id)))
        precondition(combined.count == novemberEntries.count + januaryEntries.count)
        precondition(LedgerTotals(combined).income == 1_400_000_000)
        var selectedCategories = separatedMonths
        selectedCategories.categoryIDs = [LedgerCategory.salaryID, "expense.food"]
        precondition(store.entries(filter: selectedCategories).map(\.id) ==
                     combined.filter { selectedCategories.categoryIDs.contains($0.categoryID) }.map(\.id))
        precondition(store.cycle(for: previous.paySelection)?.dateCaption == "5-dek 2026 – 4-yan 2027")
        precondition(store.cycle(for: .current)?.dateCaption == "2027-yil 5-yanvardan boshlab")
        precondition(LedgerDate.key(store.closingBalance(for: previous).date) == "2027-01-04")
        let reopened = LedgerStore(directory: directory, clock: { now })
        precondition(reopened.periodMode == .salary && reopened.payCycles == store.payCycles)
        precondition(reopened.setOpeningBalance("0", periodMode: .calendar) && reopened.defaultFilter.paySelection == nil)
    }

    @MainActor static func checkSplitSalaryHistory(directory: URL) {
        let today = LedgerDate.date("2026-12-02")!
        let store = LedgerStore(directory: directory, clock: { today })
        precondition(store.setOpeningBalance("0", periodMode: .salary))
        func pay(_ month: String, on day: String, amount: String) {
            precondition(store.saveEntry(kind: .income, amount: amount, categoryID: LedgerCategory.salaryID,
                                         note: "", date: LedgerDate.date(day)!, salaryMonth: month))
        }
        pay("2027-01", on: "2027-01-05", amount: "8000000")
        pay("2027-01", on: "2026-12-10", amount: "2000000")
        let january = LedgerFilter(paySelection: .month("2027-01"))
        precondition(store.cycle(for: january.paySelection)?.displayTitle == "Yanvar oyligi · 2027")
        func checkJanuary(_ ledger: LedgerStore) {
            let history = ledger.historyEntries(filter: january)
            precondition(history.map(\.day) == ["2027-01-05", "2026-12-10"], "Both January payments must appear")
            precondition(LedgerTotals(ledger.entries(filter: january)).income == 1_000_000_000)
        }
        checkJanuary(store)
        pay("2027-02", on: "2027-01-03", amount: "1000000")
        checkJanuary(LedgerStore(directory: directory, clock: { today }))
        let february = LedgerFilter(paySelection: .month("2027-02"))
        precondition(store.historyEntries(filter: february).map(\.day) == ["2027-01-03"])
    }

    @MainActor static func checkSalaryPeriodBoundary(directory: URL) {
        let today = LedgerDate.date("2026-12-02")!
        let store = LedgerStore(directory: directory, clock: { today })
        precondition(store.setOpeningBalance("0", periodMode: .salary))
        func add(_ kind: LedgerKind, _ amount: String, on day: String) {
            precondition(store.saveEntry(kind: kind, amount: amount,
                                         categoryID: kind == .income ? LedgerCategory.salaryID : "expense.food",
                                         note: "", date: LedgerDate.date(day)!))
        }
        add(.income, "15000000", on: "2026-12-01")
        add(.expense, "11000000", on: "2026-12-02")
        add(.expense, "2000000", on: "2027-01-02")
        add(.income, "8000000", on: "2027-01-05")

        let december = store.defaultFilter
        let january = store.adjacentSalaryOverviewMonth(from: december, step: 1)!
        let totals = LedgerTotals(store.entries(filter: december))
        precondition(totals.expense == 1_300_000_000 && totals.difference == 200_000_000)
        precondition(store.historyEntries(filter: december, kind: .expense).map(\.day) == ["2027-01-02", "2026-12-02"])
        precondition(LedgerDate.key(store.closingBalance(for: december).date) == "2027-01-04")
        precondition(store.closingBalance(for: december).amount == totals.difference)
        precondition(store.entries(filter: january).map(\.day) == ["2027-01-05"])

        add(.expense, "100", on: "2027-01-04")
        add(.expense, "200", on: "2027-01-05")
        precondition(store.historyEntries(filter: december, kind: .expense).first?.day == "2027-01-04")
        precondition(store.historyEntries(filter: january, kind: .expense).map(\.day) == ["2027-01-05"])

        // Move the salary onto the day of an existing meal, then enter another meal.
        let payday = LedgerDate.date("2027-01-02")!
        let payment = store.historyEntries(filter: january, kind: .income)[0]
        precondition(store.saveEntry(id: payment.id, kind: .income, amount: "8000000",
                                     categoryID: payment.categoryID, note: "", date: payday))
        add(.expense, "300", on: "2027-01-02")
        func checkMeals(_ saved: LedgerStore) {
            let oldMeals = saved.historyEntries(filter: december, kind: .expense)
            let newMeals = saved.historyEntries(filter: january, kind: .expense)
            precondition(oldMeals.contains { $0.amount == 200_000_000 }, "Pre-payday meal belongs to December")
            precondition(newMeals.map(\.amount) == [30_000], "Only the later meal belongs to January so far")
            precondition(saved.closingBalance(for: december).amount == 200_000_000)
            precondition(saved.closingBalance(for: december).date == payday)
            precondition(LedgerTotals(saved.entries(filter: january)).difference == 799_970_000)
        }
        checkMeals(store)
        precondition(store.deleteEntry(payment.id) && store.undoDeletion())
        checkMeals(LedgerStore(directory: directory, clock: { today }))
    }

    @MainActor static func checkSharedPayday(directory: URL) {
        let payday = LedgerDate.date("2028-03-05")!
        let store = LedgerStore(directory: directory, clock: { payday })
        precondition(store.setOpeningBalance("0", periodMode: .salary))
        func pay(_ month: String, _ amount: String) {
            precondition(store.saveEntry(kind: .income, amount: amount, categoryID: LedgerCategory.salaryID,
                                         note: "", date: payday, salaryMonth: month))
        }
        func closing(_ month: String) -> Decimal {
            let snapshot = store.closingBalance(for: LedgerFilter(paySelection: .month(month)))
            precondition(snapshot.date == payday)
            return snapshot.amount
        }

        pay("2028-03", "2000000")
        pay("2028-02", "1000000")
        precondition(closing("2028-02") == 100_000_000 && closing("2028-03") == 300_000_000)

        // A third tied month, a split payment, opening cash and same-day spending.
        pay("2028-01", "500000")
        pay("2028-02", "250000")
        precondition(store.setOpeningBalance("10000"))
        precondition(store.saveEntry(kind: .expense, amount: "50000", categoryID: "expense.food", note: "", date: payday))
        precondition(closing("2028-01") == 51_000_000 && closing("2028-02") == 176_000_000)
        precondition(closing("2028-03") == 371_000_000 && store.balance(through: payday) == 371_000_000)
        let february = LedgerFilter(paySelection: .month("2028-02"))
        let reopened = LedgerStore(directory: directory, clock: { payday })
        let breakdown = reopened.closingBalance(for: february)
        precondition(breakdown.totals.income == 175_000_000 && breakdown.totals.expense == 0)
        precondition(breakdown.amount == closing("2028-02"))
    }

    @MainActor static func checkPeriodReport(directory: URL) {
        let today = LedgerDate.date("2026-12-18")!
        let store = LedgerStore(directory: directory, clock: { today })
        func add(_ day: String, _ amount: String, _ category: String = "expense.food", planned: Bool = false) {
            precondition(store.saveEntry(kind: category == LedgerCategory.salaryID ? .income : .expense,
                                         amount: amount, categoryID: category, note: "",
                                         date: LedgerDate.date(day)!, isPlanned: planned))
        }
        add("2026-11-03", "8000", LedgerCategory.salaryID)
        add("2026-11-12", "200", "expense.transport")
        add("2026-11-19", "300")
        add("2026-11-20", "250")
        add("2026-12-02", "9000", LedgerCategory.salaryID)
        add("2026-12-02", "100")
        add("2026-12-02", "30")
        add("2026-12-08", "400", "expense.shopping")
        add("2026-12-09", "1000", planned: true)
        add("2026-12-18", "70")
        let salary = LedgerFilter(paySelection: .current)
        let report = LedgerReport(store: store, filter: salary, kind: .expense, now: today)
        precondition(report.amount == 60_000 && report.priorAmount == 50_000)
        precondition(report.current.dayCount == 17 && report.previous?.dayCount == 17)
        precondition(report.categories.map(\.amount) == [40_000, 20_000])
        precondition(report.previousCategories.map(\.amount) == [30_000, 20_000])
        precondition(report.changes.count == 3 && report.changes.last?.id == "expense.transport")
        precondition(LedgerReport.change(72_000_000, from: 0) == "+720 ming")
        precondition(LedgerReport.change(100, from: 0) == "+1 so‘m")
        precondition(LedgerReport.change(0, from: 0) == "0 so‘m")
        precondition(LedgerReport.change(0, from: 100) == "−100%")
        precondition(LedgerReport.change(report.amount, from: report.priorAmount) == "+20%")
        let calendar = LedgerReport(store: store, filter: LedgerFilter(start: today), kind: .expense, now: today)
        precondition(calendar.priorAmount == 20_000 && calendar.current.dayCount == 18)
        let income = LedgerReport(store: store, filter: salary, kind: .income, now: today)
        precondition(income.amount == 900_000 && income.priorAmount == 800_000)
        let range = LedgerFilter(period: .range, start: LedgerDate.date("2026-11-15")!, end: today,
                                 categoryIDs: ["expense.food"])
        let filtered = LedgerReport(store: store, filter: range, kind: .expense, now: today)
        precondition(filtered.amount == 75_000 && filtered.categories.map(\.id) == ["expense.food"])
        let all = LedgerReport(store: store, filter: LedgerFilter(period: .all), kind: .expense, now: today)
        precondition(all.previous == nil && all.previousCategories.isEmpty)
        for sample in [report, calendar, income, filtered, all] {
            precondition(sample.categories.reduce(0) { $0 + $1.amount } == sample.amount)
            precondition(sample.rows.reduce(0) { $0 + Decimal($1.amount) } == sample.amount)
        }
    }

    @MainActor static func checkComparison(directory: URL) {
        let store = LedgerStore(directory: directory)
        func day(_ key: String) -> Date { LedgerDate.date(key)! }
        func add(_ date: String, _ id: String, _ value: String, planned: Bool = false) {
            let kind = store.category(id)!.kind
            precondition(store.saveEntry(kind: kind, amount: value, categoryID: id, note: "Test",
                                         date: day(date), dueDate: id == kind.loanCategoryID ? day(date) : nil,
                                         isPlanned: planned), store.error ?? id)
        }
        let a = ReportWindow(day("2025-12-30"), day("2026-01-02"))
        let b = ReportWindow(day("2026-03-15"), day("2026-03-15"))
        let week = ReportWindow.recentPair(days: 7, through: day("2026-01-03"))
        precondition(LedgerDate.key(week.first.first) == "2025-12-21" && LedgerDate.key(week.first.last) == "2025-12-27")
        precondition(LedgerDate.key(week.second.first) == "2025-12-28" && LedgerDate.key(week.second.last) == "2026-01-03")
        precondition(week.first.comparisonNotes(with: week.second).isEmpty)
        let average = LedgerChange(first: 400, second: 300).dailyAverage(firstDays: 4, secondDays: 1)
        precondition(average.transition == "1 → 3" && average.percent == "+200%")
        precondition(LedgerChange(first: 0, second: 99_999_999_999_999).needsWideTile)
        let month = ReportWindow.recentPair(days: 30, through: day("2024-03-01"))
        precondition(month.first.dayCount == 30 && month.second.dayCount == 30 && LedgerDate.key(month.second.first) == "2024-02-01")
        precondition(a.comparisonNotes(with: a).first!.contains("bir xil"))
        precondition(a.comparisonNotes(with: b).count == 1)
        let overlap = a.comparisonNotes(with: ReportWindow(a.last, b.first))
        precondition(overlap.count == 2 && overlap.first!.hasPrefix("1 kun"))
        add("2025-12-29", "expense.food", "50")
        add("2025-12-30", "income.salary", "500")
        add("2026-01-02", "expense.food", "300")
        add("2026-01-02", "expense.transport", "100")
        add("2026-01-03", "income.extra", "500")
        add("2026-03-15", "income.salary", "500")
        add("2026-03-15", "income.gift", "100")
        add("2026-03-15", "expense.food", "100")
        add("2026-03-15", "expense.food", "100")
        add("2026-03-15", "expense.shopping", "100")
        add("2026-03-15", "expense.food", "5000", planned: true)
        add("2026-03-15", "income.loan", "8000")
        add("2026-03-16", "expense.food", "999")
        precondition(store.deleteCategory("expense.transport"))
        let comparison = LedgerComparison(store: store, first: a, second: b)
        precondition(comparison.income.total.percent == "+20%")
        precondition(comparison.income.categories.map(\.change.percent) == ["Yangi", "0%"])
        precondition(comparison.expense.total.percent == "−25%")
        precondition(comparison.expense.total.delta == -10_000)
        precondition(comparison.expense.explanation!.contains("kamaydi") && comparison.expense.explanation!.contains("oshdi"))
        let rows = comparison.expense.categories
        precondition(rows.count == 3 && rows.reduce(Decimal.zero) { $0 + $1.change.delta } == -10_000)
        let food = rows.first { $0.id == "expense.food" }!
        precondition(food.change.percent == "−33,3%" && food.second.count == 2 && food.first.count == 1)
        precondition(food.noteSummary == "«Test» bo‘yicha farq −100 so‘m.")
        let shopping = rows.first { $0.id == "expense.shopping" }!
        precondition(shopping.noteSummary == "«Test» faqat 2-davrda qayd etilgan (100 so‘m).")
        precondition(rows.contains { $0.category.isArchived && $0.change.percent == "−100%" })
        let same = LedgerComparison(store: store, first: b, second: b)
        precondition(same.expense.explanation == nil)
        precondition(same.expense.total.percent == "0%" && same.expense.categories.allSatisfy { $0.change.delta == 0 && $0.noteSummary == nil })
        let reverse = LedgerComparison(store: store, first: b, second: a)
        precondition(reverse.expense.total.percent == "+33,3%" && reverse.income.total.percent == "−16,7%")
        let empty = ReportWindow(day("2025-01-01"), day("2025-01-02"))
        precondition(LedgerComparison(store: store, first: empty, second: empty).income.categories.isEmpty)
        precondition(LedgerChange(first: 0, second: 0).percent == "0%")
        precondition(LedgerChange(first: 10000, second: 10001).percent == "+<0,1%")
    }

    static func checkMonthGrids() {
        // 1 January 1900 was a Monday. Advance independently of Calendar.weekday.
        var column = 0
        let calendar = LedgerDate.calendar
        for year in 1900...9999 {
            let leap = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
            let lengths = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
            for (index, length) in lengths.enumerated() {
                let month = LedgerMonth(year: year, month: index + 1)
                let grid = month.mondayFirstGrid
                precondition(LedgerMonth(grid.first) == month && calendar.component(.day, from: grid.first) == 1)
                precondition(grid.slots.lowerBound == 1 - column && grid.slots.upperBound == length, month.key)
                column = (column + length) % 7
            }
        }
        print("PASS: Monday-first calendar for all 97,200 months in 1900–9999")
    }

    @MainActor static func main() throws {
        checkMonthGrids()
        func check(_ condition: @autoclosure () throws -> Bool, _ message: String) rethrows {
            let result = try condition()
            precondition(result, message)
        }
        func rejects(_ action: () throws -> Void) {
            do { try action(); preconditionFailure("Expected rejection") } catch {}
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("hisob-test-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let november = LedgerMonth(year: 2026, month: 11)
        let today = LedgerDate.date("2026-11-11")!
        var clock = today
        let store = LedgerStore(directory: root, clock: { clock })
        checkComparison(directory: root.appendingPathComponent("comparison"))
        checkPeriodReport(directory: root.appendingPathComponent("period-report"))
        checkSharedPayday(directory: root.appendingPathComponent("shared-payday"))
        checkPayCycles(directory: root.appendingPathComponent("pay-cycles"))
        try checkVoiceDrafts(directory: root.appendingPathComponent("voice"))
        try checkVoiceBatch(directory: root.appendingPathComponent("voice-batch"))
        checkPlannedExpenses(directory: root.appendingPathComponent("planned"))
        checkSplitSalaryHistory(directory: root.appendingPathComponent("split-salary"))
        checkSalaryPeriodBoundary(directory: root.appendingPathComponent("salary-boundary"))
        check(store.isAvailable && store.state.entries.isEmpty, "Fresh ledger is empty")
        check(store.categories(.expense).contains { $0.id == "expense.loan" } &&
              store.categories(.income).contains { $0.id == "income.loan" }, "Both directions offer the built-in loan category")
        let loanDir = root.appendingPathComponent("loans")
        let loans = LedgerStore(directory: loanDir, clock: { clock })
        let due = LedgerDate.date("2026-11-25")!
        let nextMonth = LedgerDate.date("2026-12-02")!
        check(!loans.deleteCategory("expense.loan") && !loans.setDefaultCategory("income.loan"), "Loans are permanent but never preselected")
        check(loans.saveEntry(kind: .income, amount: "1000000", categoryID: "income.salary", note: "", date: today), "Salary")
        for kind in LedgerKind.allCases {
            let before = loans.balance
            check(loans.saveEntry(kind: kind, amount: "200000", categoryID: kind.loanCategoryID, note: "Ali", date: today, dueDate: due), "Open loan")
            let loan = loans.state.entries.last!
            check(loans.balance == before + (kind == .expense ? -20_000_000 : 20_000_000), "Principal moves cash")
            check(loans.saveEntry(kind: kind.opposite, amount: "50000", categoryID: kind.opposite.loanCategoryID, note: "Ali", date: today, loanID: loan.id), "Partial repayment")
            check(loans.remaining(loan) == 15_000_000, "Remaining principal")
            check(!loans.deleteEntry(loan.id), "Cannot orphan a repayment")
            check(!loans.saveEntry(kind: kind, amount: "100", categoryID: kind.loanCategoryID, note: "", date: due, loanID: loan.id), "Direction must be opposite")
            check(!loans.saveEntry(kind: kind.opposite, amount: "150001", categoryID: kind.opposite.loanCategoryID, note: "", date: due, loanID: loan.id), "Cannot overpay")
            check(loans.saveEntry(kind: kind.opposite, amount: "150000", categoryID: kind.opposite.loanCategoryID, note: "Ali", date: nextMonth, loanID: loan.id), "Close next month")
            let last = loans.state.entries.last!
            check(loans.remaining(loan) == 0 && loans.balance == before, "Paid in full")
            check(loans.deleteEntry(last.id) && loans.remaining(loan) == 15_000_000 && loans.undoDeletion() && loans.remaining(loan) == 0, "Delete/undo recalculates loan status")
            check(LedgerStore(directory: loanDir).remaining(loan) == 0, "Repayments survive reopening")
        }
        let loanHistory = LedgerFilter(start: today, end: today)
        for kind in LedgerKind.allCases {
            let rows = loans.historyEntries(filter: loanHistory, kind: kind, query: "Ali")
            check(rows.count == 1 && rows[0].loanID == nil && loans.remaining(rows[0]) == 0, "One closed history row per original loan direction")
        }
        check(loans.historyEntries(filter: .init(start: nextMonth, end: nextMonth)).isEmpty, "Repayments stay inside the original loan")
        check(loans.totals(month: november).income == 100_000_000 && loans.totals(month: november).expense == 0 && loans.expenseCategories(month: november).isEmpty, "Income and expense reports exclude both directions of principal")
        let repayments = loans.totals(month: LedgerMonth(nextMonth))
        check(repayments.hasLoanTransactions && repayments.difference == 0, "Equal repayments cancel out but still show loan activity")
        let monthly = LedgerStore(directory: root.appendingPathComponent("monthly"))
        for date in [today, nextMonth] {
            check(monthly.saveEntry(kind: .income, amount: "100000", categoryID: "income.salary", note: "", date: date), "Monthly income")
            check(monthly.saveEntry(kind: .expense, amount: "50000", categoryID: "expense.other", note: "", date: date), "Monthly expense")
        }
        check(!monthly.totals(month: november).hasLoanTransactions, "Ordinary entries do not show loan activity")
        check(monthly.saveEntry(kind: .expense, amount: "20000", categoryID: "expense.loan", note: "", date: today, dueDate: due), "November loan")
        let novemberLoan = monthly.state.entries.last!
        check(monthly.saveEntry(kind: .income, amount: "20000", categoryID: "income.loan", note: "", date: nextMonth, loanID: novemberLoan.id), "December repayment")
        let nov = monthly.totals(month: november)
        let dec = monthly.totals(month: LedgerMonth(nextMonth))
        check(nov.hasLoanTransactions && dec.hasLoanTransactions, "Loan activity appears in both the lending and repayment months")
        check(nov.loanDifference == -2_000_000 && nov.difference == 3_000_000, "November difference includes money lent")
        check(dec.loanDifference == 2_000_000 && dec.difference == 7_000_000, "December difference includes repayment")
        check(monthly.balance(through: due) == 3_000_000 && monthly.balance(through: nextMonth) == 10_000_000, "Historical closing balance stops at the selected date")
        check(monthly.setOpeningBalance("−20 000") && monthly.balance(through: nextMonth) == 8_000_000, "Negative opening balance is applied once")
        check(LedgerMoney.groupedInput("−20000,50", signed: true) == "-20 000,50", "Signed opening balance groups digits while typing")
        check(LedgerMoney.compact(dec.loanDifference, signed: true).label == "+20 ming" &&
              LedgerMoney.signedText(nov.loanDifference) == "−20 000", "Debt summaries show the direction of cash flow")
        let corrected = LedgerStore(directory: root.appendingPathComponent("corrections"))
        check(corrected.saveEntry(kind: .income, amount: "1000000", categoryID: "income.salary", note: "", date: today), "Original income")
        check(corrected.saveEntry(kind: .expense, amount: "200000", categoryID: "expense.other", note: "Ali", date: today), "Old loan entered as expense")
        let principalID = corrected.state.entries.last!.id
        check(corrected.saveEntry(kind: .income, amount: "200000", categoryID: "income.other", note: "Ali", date: due), "Old repayment entered as income")
        let paymentID = corrected.state.entries.last!.id
        check(corrected.totals(month: november).income == 120_000_000, "Reproduce inflated income")
        check(corrected.saveEntry(id: principalID, kind: .expense, amount: "200000", categoryID: "expense.loan", note: "Ali", date: today, dueDate: due), "Reclassify the original loan")
        check(corrected.saveEntry(id: paymentID, kind: .income, amount: "200000", categoryID: "income.loan", note: "Ali", date: due, loanID: principalID), "Link existing repayment in place")
        check(corrected.state.entries.count == 3 && corrected.balance == 100_000_000 && corrected.totals(month: november).income == 100_000_000, "Correction fixes monthly income without moving cash again")
        try check(try LedgerMoney.parse("45 000,50") == 4_500_050, "Exact tiyin parse")
        try check(try LedgerMoney.parse("0.01") == 1, "Minimum positive amount")
        for text in ["", "-1", "0", "1.234", "nan", "1e5", "1,2.3", "999999999999999999999"] {
            rejects { _ = try LedgerMoney.parse(text) }
        }
        check(LedgerMoney.groupedInput("24000000") == "24 000 000", "Group live integer input")
        check(LedgerMoney.groupedInput("25000,50") == "25 000,50", "Preserve fractional typing")
        check(LedgerMoney.groupedInput("1234,") == "1 234,", "Preserve unfinished decimal")
        try check(try LedgerMoney.parse("24", unit: .million) == 2_400_000_000, "Millions scale to exact tiyin")
        try check(try LedgerMoney.parse("25", unit: .thousand) == 2_500_000, "Thousands scale to exact tiyin")
        try check(try LedgerMoney.parse("0,00000001", unit: .million) == 1, "Smallest tiyin survives million conversion")
        check(LedgerMoney.text(2_400_000_000, unit: .million) == "24", "Compact million display")
        check(LedgerMoney.text(2_500_000, unit: .thousand) == "25", "Compact thousand display")
        for unit in LedgerAmountUnit.allCases {
            for value: Int64 in [1, 25_001, 2_400_000_001, LedgerMoney.maximum] {
                try check(try LedgerMoney.parse(LedgerMoney.text(Decimal(value), unit: unit), unit: unit) == value, "Unit switching preserves every tiyin")
            }
        }
        rejects { _ = try LedgerMoney.parse("1000000", unit: .million) }
        rejects { _ = try LedgerMoney.parse("0,000000001", unit: .million) }
        check(LedgerMoney.compact(132_500_000).label == "≈ 1,33 mln", "Rounded million indicates approximation")
        check(LedgerMoney.compact(2_400_000_000).label == "24 mln", "Exact million does not indicate approximation")
        check(LedgerMoney.compact(1_367_500_000).label == "≈ 13,68 mln", "Summary rounds to two decimals")
        check(LedgerMoney.compact(-132_500_000).label == "≈ -1,33 mln", "Negative rounding preserves sign")
        check(LedgerMoney.compact(2_500_000).label == "25 ming", "Thousands stay short")
        check(LedgerMoney.compact(0).label == "0 so‘m", "Zero remains exact")
        check(LedgerMoney.compact(99_999_999).label == "≈ 1 mln", "Rounding across a magnitude boundary promotes unit")
        check(LedgerMoney.text(132_500_000) == "1 325 000", "Exact line retains original amount")
        let chartItems = [LedgerCategoryTotal(category: LedgerCategory.defaults[0], amount: 100),
                          LedgerCategoryTotal(category: LedgerCategory.defaults[1], amount: 300)]
        let slices = LedgerExpenseSlice.make(chartItems)
        check(slices.count == 2 && slices[0].start == 0 && slices[0].end == 0.25, "First category occupies exact quarter")
        check(slices[1].start == 0.25 && slices[1].end == 1, "Slices fill the ring without overlap")
        check(LedgerExpenseSlice.make([]).isEmpty, "No expenses produces no chart slices")
        check(LedgerExpenseSlice.make([.init(category: LedgerCategory.defaults[0], amount: 0)]).isEmpty, "Zero totals cannot divide by zero")
        check(store.setOpeningBalance("1 000.25"), "Opening balance saves")
        check(store.saveEntry(kind: .income, amount: "8000000", categoryID: "income.salary", note: "Oylik", date: today), "Income saves")
        check(store.saveEntry(kind: .expense, amount: "45000.50", categoryID: "expense.food", note: "Tushlik", date: today), "Expense saves")
        let expense = store.state.entries.last!
        check(store.saveEntry(kind: .expense, amount: "12000", categoryID: "expense.transport", note: "Avtobus", date: LedgerDate.date("2026-10-31")!), "Previous month saves")
        let mealAndTransport = LedgerFilter(period: .range, start: LedgerDate.date("2026-10-31")!, end: today,
                                            categoryIDs: ["expense.food", "expense.transport"])
        let selectedEntries = store.entries(filter: mealAndTransport)
        check(selectedEntries.count == 2 && LedgerTotals(selectedEntries).expense == 5_700_050, "Report sums both selected categories")
        check(LedgerTotals(selectedEntries).income == 0 && store.expenseCategories(entries: selectedEntries).count == 2,
              "Report totals and chart use the same category selection")
        var alternateMonths = LedgerFilter(calendarMonthIDs: ["2026-10", "2026-12"])
        check(store.entries(filter: alternateMonths).map(\.day) == ["2026-10-31"], "Skip months between two selected calendar months")
        alternateMonths.categoryIDs = ["expense.food"]
        check(store.entries(filter: alternateMonths).isEmpty, "Intersect month and category selections")
        let shortRange = LedgerFilter(period: .range, start: LedgerDate.date("2026-12-01")!, end: LedgerDate.date("2026-12-15")!)
        check(shortRange.reportPeriodTitle == "1–15 dek 2026", "Date summary shows both selected days")
        check(store.totals(month: november).income == 800_000_000, "Monthly income")
        check(store.totals(month: november).expense == 4_500_050, "Monthly expense excludes October")
        var filter = LedgerFilter(start: today, end: today)
        check(filter.period.differenceTitle == "Qoldiqdagi o‘zgarish" && filter.period.reportTitle == "Oy hisoboti", "Monthly totals name their period")
        check(store.entries(filter: filter).count == 2, "Month filter excludes October")
        filter.period = .year
        check(filter.period.differenceTitle == "Qoldiqdagi o‘zgarish" && filter.period.reportTitle == "Yil hisoboti", "Year totals name their period")
        check(store.entries(filter: filter).count == 3, "Year includes both months")
        let reportEntries = store.entries(filter: filter, newestFirst: false)
        check(reportEntries.map(\.id) == store.state.entries.map(\.id), "Report avoids sorting while including the whole year")
        check(store.entries(filter: filter).last?.day == "2026-10-31", "History still lists the oldest day last")
        check(store.expenseCategories(entries: reportEntries).map(\.amount) == [4_500_050, 1_200_000], "Category report totals are sorted by expense and exclude income")
        filter.period = .range
        check(filter.period.differenceTitle == "Qoldiqdagi o‘zgarish" && filter.period.reportTitle == "Davr hisoboti", "Custom range totals name their period")
        filter.start = LedgerDate.date("2026-10-31")!
        check(store.entries(filter: filter).count == 3, "Range includes both boundary days")
        filter.categoryIDs = ["expense.food"]
        let food = store.entries(filter: filter, query: "TUSHLIK")
        check(LedgerTotals(food).expense == 4_500_050 && LedgerTotals(food).income == 0, "Sum exactly the filtered rows")
        check(store.expenseCategories(entries: food).first?.amount == 4_500_050, "Chart uses same filtered rows")
        filter.period = .day
        check(filter.period.differenceTitle == "Qoldiqdagi o‘zgarish" && filter.period.reportTitle == "Kun hisoboti", "Day totals name their period")
        check(store.entries(filter: filter).isEmpty, "Day and category apply together")
        filter.categoryIDs.removeAll()
        filter.shift(by: 1)
        check(LedgerDate.key(filter.start) == "2026-11-01", "Day navigation crosses month boundary")
        check(store.balance == 794_399_975, "Opening balance plus all signed entries")
        check(store.entries(month: november, query: "TUSHLIK").map(\.id) == [expense.id], "Case insensitive search")
        check(store.entries(kind: .expense, categoryIDs: ["expense.transport"]).count == 1, "Kind and category filters")
        check(store.entries(from: today, through: today).count == 2, "Inclusive day range")
        check(!store.saveEntry(kind: .expense, amount: "500", categoryID: "income.salary", note: "", date: today), "Reject mismatched category")
        check(!store.saveEntry(kind: .income, amount: "0", categoryID: "income.salary", note: "", date: today), "Reject zero")
        check(store.state.entries.count == 3, "Invalid writes do not alter entries")
        check(store.saveEntry(id: expense.id, kind: .expense, amount: "50000", categoryID: "expense.food", note: "Kechki ovqat", date: today), "Edit saves")
        check(store.state.entries.count == 3 && store.totals(month: november).expense == 5_000_000, "Edit replaces entry without duplication")
        check(store.deleteEntry(expense.id), "Delete saves")
        check(store.totals(month: november).expense == 0, "Deleted expense excluded")
        check(store.undoDeletion(), "Undo succeeds")
        check(store.totals(month: november).expense == 5_000_000, "Undo restores exact entry")
        check(store.deleteEntry(expense.id), "Second delete")
        clock = today.addingTimeInterval(11)
        check(!store.undoDeletion(), "Expired undo rejected")
        check(store.addCategory(name: "Ta’lim", kind: .expense), "Custom category")
        check(!store.addCategory(name: " ta’lim ", kind: .expense), "Duplicate category rejected")
        let custom = store.state.categories.last!
        check(store.saveEntry(kind: .expense, amount: "250.75", categoryID: custom.id, note: "Kitob", date: today), "Custom category usable")
        let restored = LedgerStore(directory: root, clock: { clock })
        check(restored.state == store.state, "Persistence round trip")
        check(restored.expenseCategories(month: november).first?.amount == 25_075, "Category report")
        check(november.shifted(by: 2) == LedgerMonth(year: 2027, month: 1), "Year boundary")
        let file = root.appendingPathComponent("ledger.json")
        let marker = Date(timeIntervalSince1970: 1_600_000_000)
        try FileManager.default.setAttributes([.modificationDate: marker], ofItemAtPath: file.path)
        let current = restored.state.entries.last!
        check(restored.saveEntry(id: current.id, kind: current.kind, amount: LedgerMoney.input(current.amount),
                                 categoryID: current.categoryID, note: current.note, date: LedgerDate.date(current.day)!), "Unchanged entry succeeds")
        check(restored.setOpeningBalance("1 000,25"), "Unchanged balance succeeds")
        try check(try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date == marker,
                  "Unchanged edits leave the atomic file untouched")
        let originalData = try Data(contentsOf: file)
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        let beforeFailedWrite = restored.state
        check(!restored.setOpeningBalance("999"), "Failed disk write is reported")
        check(restored.state == beforeFailedWrite, "Failed disk write must not update in-memory totals")
        try FileManager.default.removeItem(at: file)
        try originalData.write(to: file)
        let corrupt = Data("broken json".utf8)
        try corrupt.write(to: file)
        let broken = LedgerStore(directory: root)
        check(!broken.isAvailable, "Corrupt storage is not treated as empty")
        check(!broken.setOpeningBalance("500"), "Corrupt storage cannot be overwritten")
        try check(try Data(contentsOf: file) == corrupt, "Corrupt original preserved")
        var invalidState = restored.state
        invalidState.entries[0].categoryID = "missing.category"
        let invalidData = try JSONEncoder().encode(invalidState)
        try invalidData.write(to: file)
        let invalid = LedgerStore(directory: root)
        check(!invalid.isAvailable, "Load validates records in otherwise well-formed JSON")
        check(!invalid.setOpeningBalance("0"), "A no-op cannot acknowledge an unavailable ledger")
        check(!invalid.setOpeningBalance("100"), "An invalid record blocks even unrelated writes")
        try check(try Data(contentsOf: file) == invalidData, "Preserve the invalid file for recovery")
        // Legacy records and archived-category fixtures use on-disk JSON, not model defaults.
        let archiveRoot = root.appendingPathComponent("archive")
        try FileManager.default.createDirectory(at: archiveRoot, withIntermediateDirectories: true)
        let legacy = Data("""
        {"version":1,"openingBalance":0,"entries":[],"categories":[
          {"id":"expense.other","name":"Boshqa","kind":"expense","symbol":"tag"},
          {"id":"income.other","name":"Boshqa","kind":"income","symbol":"tag"},
          {"id":"old","name":"Eski","kind":"expense","symbol":"tag","isArchived":true}]}
        """.utf8)
        try legacy.write(to: archiveRoot.appendingPathComponent("ledger.json"))
        let archivedFixture = LedgerStore(directory: archiveRoot)
        check(archivedFixture.isAvailable, "Old ledgers with absent default/archive fields remain readable")
        check(archivedFixture.categories(.income).contains { $0.isLoan } && archivedFixture.categories(.expense).contains { $0.isLoan }, "Legacy stores gain permanent loan categories")
        check(!archivedFixture.categories(.expense).contains { $0.id == "old" }, "Archived categories must be excluded from new entry choices")
        let managed = LedgerStore(directory: root.appendingPathComponent("managed"), clock: { clock })
        check(managed.defaultCategory(.expense)?.id == "expense.food", "Legacy initial expense default")
        check(managed.defaultCategory(.income)?.id == "income.salary", "Legacy initial income default")
        check(managed.setDefaultCategory("expense.transport"), "Choose expense default")
        check(managed.setDefaultCategory("income.gift"), "Choose income default independently")
        check(managed.defaultCategory(.expense)?.id == "expense.transport", "Income choice leaves expense default intact")
        check(managed.saveEntry(kind: .expense, amount: "12500.50", categoryID: "expense.transport", note: "Yo‘l", date: today), "Create before archive")
        let historical = managed.state.entries[0]
        let balanceBeforeArchive = managed.balance
        check(managed.deleteCategory("expense.transport"), "Used category can be removed from choices")
        check(managed.category("expense.transport")?.isArchived == true, "Used category archived")
        check(managed.state.entries == [historical] && managed.balance == balanceBeforeArchive, "Archive preserves entries and totals exactly")
        check(managed.expenseCategories(month: november).first?.amount == 1_250_050, "Archive remains in report")
        check(managed.entries(query: "Transport").count == 1, "Archive remains searchable")
        check(managed.defaultCategory(.expense)?.id == "expense.other", "Archived default falls back to Boshqa")
        check(!managed.setDefaultCategory("expense.transport"), "Archived default rejected")
        check(!managed.saveEntry(kind: .expense, amount: "10", categoryID: "expense.transport", note: "", date: today), "New entries cannot use archived categories")
        check(managed.saveEntry(id: historical.id, kind: .expense, amount: "12500.50", categoryID: "expense.transport", note: "Tahrir", date: today), "Old entry may retain archive while editing")
        check(managed.saveEntry(kind: .expense, amount: "10", categoryID: "expense.food", note: "", date: today), "Active category still usable")
        let otherEntry = managed.state.entries.last!
        check(!managed.saveEntry(id: otherEntry.id, kind: .expense, amount: "10", categoryID: "expense.transport", note: "", date: today), "Another entry cannot switch into archive")
        check(managed.deleteCategory("expense.home") && managed.category("expense.home") == nil, "Unused category permanently deleted")
        check(!managed.deleteCategory("expense.other") && !managed.deleteCategory("income.other"), "Boshqa fallbacks protected")
        check(!managed.deleteCategory("missing"), "Missing category cannot be deleted")
        check(managed.deleteEntry(otherEntry.id), "Delete entry before category")
        check(managed.deleteCategory("expense.food"), "Category with pending undo can be archived")
        check(managed.undoDeletion(), "Undo still works after category archival")
        check(managed.state.entries.contains(otherEntry), "Undo restores original record")
        let reopened = LedgerStore(directory: root.appendingPathComponent("managed"))
        check(reopened.isAvailable && reopened.state == managed.state, "Archives and defaults persist together")
        check(reopened.defaultCategory(.income)?.id == "income.gift", "Income default persists")
        let managedFile = root.appendingPathComponent("managed/ledger.json")
        let managedBefore = managed.state
        try FileManager.default.removeItem(at: managedFile)
        try FileManager.default.createDirectory(at: managedFile, withIntermediateDirectories: false)
        check(!managed.deleteCategory("income.gift"), "Failed category deletion write reported")
        check(!managed.setDefaultCategory("income.salary"), "Failed default write reported")
        check(managed.state == managedBefore, "Failed writes preserve defaults and categories in memory")
        print("PASS: money, month boundaries, filters, editing, deletion/undo, categories, persistence, corrupt-file protection")
    }
}
