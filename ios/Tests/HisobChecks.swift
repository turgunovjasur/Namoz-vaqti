import Foundation

@main struct HisobChecks {
    @MainActor static func main() throws {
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
        check(store.totals(month: november).income == 800_000_000, "Monthly income")
        check(store.totals(month: november).expense == 4_500_050, "Monthly expense excludes October")
        var filter = LedgerFilter(start: today, end: today)
        check(filter.period.differenceTitle == "Oy bo‘yicha farq" && filter.period.reportTitle == "Oy hisoboti", "Monthly totals name their period")
        check(store.entries(filter: filter).count == 2, "Month filter excludes October")
        filter.period = .year
        check(filter.period.differenceTitle == "Yil bo‘yicha farq" && filter.period.reportTitle == "Yil hisoboti", "Year totals name their period")
        check(store.entries(filter: filter).count == 3, "Year includes both months")
        let reportEntries = store.entries(filter: filter, newestFirst: false)
        check(reportEntries.map(\.id) == store.state.entries.map(\.id), "Report avoids sorting while including the whole year")
        check(store.entries(filter: filter).last?.day == "2026-10-31", "History still lists the oldest day last")
        check(store.expenseCategories(entries: reportEntries).map(\.amount) == [4_500_050, 1_200_000], "Category report totals are sorted by expense and exclude income")
        filter.period = .range
        check(filter.period.differenceTitle == "Davr bo‘yicha farq" && filter.period.reportTitle == "Davr hisoboti", "Custom range totals name their period")
        filter.start = LedgerDate.date("2026-10-31")!
        check(store.entries(filter: filter).count == 3, "Range includes both boundary days")
        filter.categoryID = "expense.food"
        let food = store.entries(filter: filter, query: "TUSHLIK")
        check(LedgerTotals(food).expense == 4_500_050 && LedgerTotals(food).income == 0, "Sum exactly the filtered rows")
        check(store.expenseCategories(entries: food).first?.amount == 4_500_050, "Chart uses same filtered rows")
        filter.period = .day
        check(filter.period.differenceTitle == "Kun bo‘yicha farq" && filter.period.reportTitle == "Kun hisoboti", "Day totals name their period")
        check(store.entries(filter: filter).isEmpty, "Day and category apply together")
        filter.categoryID = nil
        filter.shift(by: 1)
        check(LedgerDate.key(filter.start) == "2026-11-01", "Day navigation crosses month boundary")
        check(store.balance == 794_399_975, "Opening balance plus all signed entries")
        check(store.entries(month: november, query: "TUSHLIK").map(\.id) == [expense.id], "Case insensitive search")
        check(store.entries(kind: .expense, categoryID: "expense.transport").count == 1, "Kind and category filters")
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
