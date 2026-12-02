import SwiftUI

enum HisobStyle {
    static let mint = Palette.adaptive(
        UIColor(red: 0.92, green: 0.97, blue: 0.94, alpha: 1),
        UIColor(red: 0.10, green: 0.20, blue: 0.15, alpha: 1))
    static let ink = Palette.adaptive(
        UIColor(red: 0.06, green: 0.19, blue: 0.15, alpha: 1),
        UIColor(red: 0.90, green: 0.94, blue: 0.91, alpha: 1))
    static let red = Palette.adaptive(
        UIColor(red: 0.75, green: 0.16, blue: 0.18, alpha: 1),
        UIColor(red: 1, green: 0.52, blue: 0.52, alpha: 1))
    static let green = Palette.adaptive(
        UIColor(red: 0.02, green: 0.38, blue: 0.25, alpha: 1),
        UIColor(red: 0.43, green: 0.82, blue: 0.64, alpha: 1))
    static func loanColor(_ amount: Decimal) -> Color {
        if amount == 0 { return .secondary }
        return amount > 0 ? green : red
    }
    static let buttonGreen = Color(red: 0.02, green: 0.38, blue: 0.25)
    static let weekend = Palette.adaptive(
        UIColor(red: 0.58, green: 0.28, blue: 0.06, alpha: 1),
        UIColor(red: 1, green: 0.68, blue: 0.36, alpha: 1))
}

struct LedgerEditorRoute: Identifiable {
    let id = UUID()
    var entry: LedgerEntry?
}

struct HisobView: View {
    @EnvironmentObject private var store: LedgerStore
    @EnvironmentObject private var loanAlerts: LedgerLoanAlerts
    @EnvironmentObject private var menus: MenuStore
    @State private var filter = LedgerFilter()
    @State private var editor: LedgerEditorRoute?
    @State private var settings = false
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var balanceHelp = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.cardGap, pinnedViews: [.sectionHeaders]) {
                    if !store.isAvailable {
                        Label(store.error ?? "Hisobni ochib bo‘lmadi", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red).padding().background(Color.red.opacity(0.06), in: RoundedRectangle(cornerRadius: AppRadius.card))
                    } else {
                        let entries = store.entries(filter: filter, newestFirst: filter.showsRecentEntries)
                        LedgerPeriodSelector(filter: $filter)
                        summary(LedgerTotals(entries))
                        if let issue = loanAlerts.issue {
                            Label(issue, systemImage: "bell.badge").font(.footnote).foregroundStyle(.secondary)
                        }
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Umumiy qoldiq").font(.subheadline).foregroundStyle(.secondary)
                                Text(LedgerMoney.text(store.balance(through: filter.days.upperBound)) + " so‘m").font(.title3.weight(.semibold))
                                    .monospacedDigit().accessibilityIdentifier("hisob.balance")
                            }
                            Spacer()
                            Button { balanceHelp = true } label: { Image(systemName: "info.circle").appIconTarget() }
                                .accessibilityLabel("Umumiy qoldiq qanday hisoblanadi?")
                        }.padding(.horizontal, 16).padding(.vertical, 10)
                            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                        Section {
                            if filter.showsRecentEntries {
                                let history = entries.filter { $0.loanID == nil }
                                if history.isEmpty {
                                    if filter.categoryID == nil {
                                        LedgerEmptyView(title: "Bu oyda yozuvlar yo‘q", message: "Kirim yoki chiqimni kiritish uchun «Yozuv qo‘shish»ni bosing.")
                                    } else {
                                        LedgerEmptyView(title: "Yozuv topilmadi", message: "Boshqa kategoriyani tanlang yoki filtrni tozalang.")
                                    }
                                } else {
                                    LedgerEntryGroups(entries: Array(history.prefix(5)), onOpen: { editor = .init(entry: $0) })
                                }
                            }
                        } header: {
                            NavigationLink { LedgerHistoryView(filter: $filter) } label: {
                                HStack {
                                    Text("Yozuvlar tarixi").font(.title2.bold())
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.subheadline.weight(.semibold))
                                }.foregroundStyle(HisobStyle.ink).contentShape(Rectangle())
                            }
                            .padding(.vertical, 10)
                            .background(Palette.paper)
                        }
                    }
                }.padding(AppSpacing.pageInset)
            }
            .background(Palette.paper)
            .menuHeader(AppModule.hisob.title, module: .hisob)
            .toolbar {
                AppToolbarActions {
                    NavigationLink { LedgerReportView(filter: $filter) } label: {
                        Image(systemName: "chart.bar").appIconTarget()
                    }.accessibilityLabel(filter.period.reportTitle)
                    Button { settings = true } label: {
                        ModuleSettingsIcon(module: .hisob)
                    }.accessibilityLabel("Hisob sozlamalari")
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    LedgerUndoBar()
                    Button { editor = .init() } label: {
                        Label("Yozuv qo‘shish", systemImage: "plus")
                    }.buttonStyle(AppPrimaryButtonStyle()).disabled(!store.isAvailable)
                        .accessibilityIdentifier("hisob.add")
                }.padding(.horizontal, AppSpacing.pageInset).padding(.top, 8).padding(.bottom, 12)
                    .background(Palette.paper)
            }
            .onAppear { openWidgetEntry() }
            .onChange(of: menus.pendingLedgerEntry) { _ in openWidgetEntry() }
            .sheet(item: $editor) { route in LedgerEntrySheet(entry: route.entry) }
            .sheet(isPresented: $settings) { LedgerSettingsView() }
            .sheet(isPresented: $balanceHelp) { balanceBreakdown }
            .tint(HisobStyle.green)
        }
    }
    private var balanceBreakdown: some View {
        let totals = store.totals(through: filter.days.upperBound)
        let cutoff = filter.days.upperBound
        let month = LedgerMonth(cutoff)
        let day = LedgerDate.calendar.component(.day, from: cutoff)
        let asOf = "\(String(month.year))-yil \(day)-\(LedgerMonth.names[month.month - 1].lowercased()) holatiga"
        return NavigationStack {
            Form {
                Section {
                    balanceRow("Boshlang‘ich qoldiq", Decimal(store.state.openingBalance))
                    balanceRow("Jami kirim", totals.income, sign: "+")
                    balanceRow("Jami chiqim", totals.expense, sign: "−")
                    if totals.loanIn > 0 { balanceRow("Qarz kirimi", totals.loanIn, sign: "+") }
                    if totals.loanOut > 0 { balanceRow("Qarz chiqimi", totals.loanOut, sign: "−") }
                    balanceRow("Umumiy qoldiq", Decimal(store.state.openingBalance) + totals.difference)
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("hisob.balance.total")
                } header: {
                    Text(filter.period == .all ? "Barcha oylar bo‘yicha" : asOf).textCase(nil)
                }
                .listRowBackground(Palette.card)
            }
            .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
            .menuHeader("Umumiy qoldiq")
            .toolbar { SheetCloseAction { balanceHelp = false } }
        }
        .tint(HisobStyle.green)
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func balanceRow(_ label: String, _ amount: Decimal, sign: String = "") -> some View {
        let prefix = amount == 0 ? "" : sign
        return LabeledContent {
            Text(prefix + LedgerMoney.text(amount) + " so‘m")
                .monospacedDigit().foregroundStyle(HisobStyle.ink)
        } label: {
            Text(label)
        }
    }

    private func openWidgetEntry() {
        guard menus.pendingLedgerEntry, menus.preferences.contains(.hisob) else { return }
        menus.pendingLedgerEntry = false
        if store.isAvailable { editor = .init() }
    }
    private func summary(_ total: LedgerTotals) -> some View {
        let display = LedgerMoney.compact(total.difference)
        let differenceColor = total.difference < 0 ? HisobStyle.red : HisobStyle.green
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(filter.period.differenceTitle).font(.subheadline).foregroundStyle(HisobStyle.ink)
                    (Text(display.number).font(.system(size: 34, weight: .bold, design: .rounded)) + Text(" " + display.suffix).font(.title3))
                        .foregroundStyle(differenceColor).minimumScaleFactor(0.65).lineLimit(1)
                        .accessibilityLabel("\(filter.period.differenceTitle) \(display.label)")
                    Text(LedgerMoney.text(total.difference) + " so‘m")
                        .font(.subheadline).monospacedDigit().foregroundStyle(HisobStyle.ink)
                        .accessibilityIdentifier("hisob.month.exact")
                }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                if total.hasLoanTransactions {
                    summaryValue("Qarz", total.loanDifference, color: HisobStyle.loanColor(total.loanDifference), signed: true)
                }
            }
            Divider()
            HStack(alignment: .top, spacing: 12) {
                summaryValue("Kirim", total.income, color: HisobStyle.green)
                summaryValue("Chiqim", total.expense, color: HisobStyle.red)
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }
    private func summaryValue(_ title: String, _ amount: Decimal, color: Color, signed: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline).foregroundStyle(color)
            Text(LedgerMoney.compact(amount, signed: signed).label).foregroundStyle(color).font(.title3.weight(.semibold)).minimumScaleFactor(0.7).lineLimit(1)
            Text((signed ? LedgerMoney.signedText(amount) : LedgerMoney.text(amount)) + " so‘m")
                .font(.subheadline).monospacedDigit().foregroundStyle(HisobStyle.ink).fixedSize(horizontal: false, vertical: true)
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}

struct LedgerPeriodSelector: View {
    @EnvironmentObject private var store: LedgerStore
    @Binding var filter: LedgerFilter
    var loanDates = false
    @State private var showingFilter = false

    var body: some View {
        VStack(spacing: 1) {
            HStack {
                if filter.period != .range && filter.period != .all { arrow(-1) }
                Spacer(minLength: 0)
                Button {
                    InputKeyboard.dismiss()
                    showingFilter = true
                } label: {
                    HStack(spacing: 5) {
                        Text(filter.title).font(.headline)
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                    }.frame(minHeight: AppControl.minimumHeight)
                }.accessibilityIdentifier("hisob.month")
                    .accessibilityHint("Davr yoki kategoriyani tanlash")
                Spacer(minLength: 0)
                if filter.period != .range && filter.period != .all { arrow(1) }
            }
            if let id = filter.categoryID, let category = store.category(id) {
                Text(category.displayName).font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.horizontal, 4).padding(.bottom, filter.categoryID == nil ? 0 : 6)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
            .foregroundStyle(HisobStyle.ink)
            .sheet(isPresented: $showingFilter) {
                LedgerFilterSheet(initial: filter, loanDates: loanDates) { filter = $0 }
            }
    }

    private func arrow(_ step: Int) -> some View {
        Button {
            InputKeyboard.dismiss()
            filter.shift(by: step)
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right").appIconTarget()
        }.accessibilityLabel((step < 0 ? "Oldingi " : "Keyingi ") +
                             (filter.period == .day ? "kun" : filter.period.rawValue.lowercased()))
    }
}

private struct LedgerFilterSheet: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: LedgerFilter
    @State private var isRange: Bool
    @State private var hasRangeDraft: Bool
    @State private var rangeStart: Date
    @State private var rangeEnd: Date
    let apply: (LedgerFilter) -> Void

    let loanDates: Bool

    init(initial: LedgerFilter, loanDates: Bool, apply: @escaping (LedgerFilter) -> Void) {
        self.loanDates = loanDates
        var single = initial
        if initial.period == .range { single.period = .day }
        _draft = State(initialValue: single)
        _isRange = State(initialValue: initial.period == .range)
        _hasRangeDraft = State(initialValue: initial.period == .range)
        let range = initial.period == .all ? LedgerFilter(start: initial.start).days : initial.days
        _rangeStart = State(initialValue: range.lowerBound)
        _rangeEnd = State(initialValue: range.upperBound)
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                    if loanDates {
                        Button("Barcha davrlar") {
                            apply(LedgerFilter(period: .all))
                            dismiss()
                        }.frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    } else {
                        HStack {
                            Text("Kategoriya")
                            Spacer()
                            Picker("Kategoriya", selection: $draft.categoryID) {
                                Text("Barchasi").tag(nil as String?)
                                ForEach([LedgerKind.income, .expense]) { kind in
                                    Section(kind.title) {
                                        ForEach(store.categories(kind, includeArchived: true)) { category in
                                            Text(category.displayName).tag(Optional(category.id))
                                        }
                                    }
                                }
                            }.labelsHidden()
                        }.padding(.horizontal, 14).frame(minHeight: AppControl.minimumHeight)
                            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(loanDates ? "Qaytarish sanasi" : "Davr").font(.subheadline).foregroundStyle(.secondary)
                        HStack(spacing: 2) {
                            modeButton("Sana", range: false)
                            modeButton("Oraliq", range: true)
                        }.padding(2).background(.quaternary, in: RoundedRectangle(cornerRadius: AppRadius.control))
                    }
                    if isRange {
                        VStack(spacing: 8) {
                            DatePicker("Boshlanish", selection: Binding(get: { rangeStart }, set: {
                                rangeStart = $0
                                rangeEnd = max(rangeEnd, $0)
                            }), displayedComponents: .date)
                                .accessibilityIdentifier("hisob.range.start")
                            Divider()
                            DatePicker("Tugash", selection: $rangeEnd,
                                       in: LedgerDate.calendar.startOfDay(for: rangeStart)..., displayedComponents: .date)
                                .accessibilityIdentifier("hisob.range.end")
                        }.padding(14).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                            .environment(\.locale, Locale(identifier: "uz_Latn_UZ"))
                            .environment(\.calendar, LedgerDate.calendar)
                    } else {
                        LedgerDateGrid(filter: $draft)
                        Label(draft.period == .day ? draft.title : spanLabel, systemImage: "calendar")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if !loanDates {
                        Button("Filtrlarni tozalash") {
                            apply(LedgerFilter())
                            dismiss()
                        }
                        .frame(minHeight: AppControl.minimumHeight)
                    }
                }.padding(AppSpacing.pageInset)
            }
            .background(Palette.paper)
            .formHeader("Filtrlar")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Bekor qilish") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Qo‘llash") {
                        var result = draft
                        if isRange {
                            result.period = .range
                            result.start = rangeStart
                            result.end = rangeEnd
                        }
                        apply(result)
                        dismiss()
                    }
                }
            }
        }.tint(HisobStyle.green)
            .presentationDragIndicator(.visible)
            .presentationDetents(isRange ? [.fraction(0.72), .large] : [.large])
    }

    private func modeButton(_ title: String, range: Bool) -> some View {
        let selected = isRange == range
        return Button {
            if range && !hasRangeDraft {
                let days = draft.period == .all ? LedgerFilter(start: draft.start).days : draft.days
                rangeStart = days.lowerBound
                rangeEnd = days.upperBound
                hasRangeDraft = true
            }
            isRange = range
        } label: {
            Text(title).font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                .foregroundStyle(selected ? .white : Color.primary)
                .background(selected ? HisobStyle.buttonGreen : .clear, in: RoundedRectangle(cornerRadius: AppRadius.control))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var spanLabel: String {
        if draft.period == .all { return draft.title }
        var span = draft
        let days = draft.days
        span.period = .range
        span.start = days.lowerBound
        span.end = days.upperBound
        return span.title
    }
}

private struct LedgerDateGrid: View {
    @Binding var filter: LedgerFilter
    private let calendar = LedgerDate.calendar
    private var month: LedgerMonth { LedgerMonth(filter.start) }

    var body: some View {
        VStack(spacing: 0) {
            navigationRow(year: true)
            Divider()
            navigationRow(year: false)
            Divider()
            days
        }.padding(6)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
            .overlay(RoundedRectangle(cornerRadius: AppRadius.card).strokeBorder(.secondary.opacity(0.2)))
    }

    private func navigationRow(year: Bool) -> some View {
        let title = year ? String(month.year) : LedgerMonth.names[month.month - 1]
        let precision: LedgerPeriod = year ? .year : .month
        return HStack(spacing: 0) {
            navigationArrow(-1, year: year)
            Button {
                choose(year: month.year, month: month.month, precision: precision)
            } label: {
                Text(title).font(.headline)
                    .foregroundStyle(filter.period == precision ? HisobStyle.green : Color.primary)
                    .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                    .background(filter.period == precision ? HisobStyle.mint : .clear, in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityIdentifier(year ? "hisob.calendar.year" : "hisob.calendar.month")
                .accessibilityAddTraits(filter.period == precision ? .isSelected : [])
            navigationArrow(1, year: year)
        }
    }

    private func navigationArrow(_ step: Int, year: Bool) -> some View {
        let target = year ? LedgerMonth(year: month.year + step, month: month.month) : month.shifted(by: step)
        return Button {
            choose(year: target.year, month: target.month, precision: year ? .year : .month)
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .appIconTarget()
        }.disabled(target == month || !(1900...9999).contains(target.year))
            .accessibilityLabel((step < 0 ? "Oldingi " : "Keyingi ") + (year ? "yil" : "oy"))
            .accessibilityIdentifier("hisob.calendar." + (year ? "year" : "month") + (step < 0 ? ".previous" : ".next"))
    }

    private var days: some View {
        let first = calendar.dateInterval(of: .month, for: filter.start)!.start
        let blanks = (calendar.component(.weekday, from: first) + 5) % 7
        let count = calendar.range(of: .day, in: .month, for: first)!.count
        let weekdays = ["Du", "Se", "Cho", "Pa", "Ju", "Sha", "Ya"]
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
            ForEach(weekdays.indices, id: \.self) { index in
                Text(weekdays[index]).font(.caption).foregroundStyle(index >= 5 ? HisobStyle.weekend : .secondary)
                    .frame(minHeight: 32)
            }
            ForEach(0..<(blanks + count), id: \.self) { slot in
                let day = slot - blanks + 1
                if day <= 0 { Color.clear.accessibilityHidden(true) }
                else {
                    cell(String(day), selected: filter.period == .day && day == calendar.component(.day, from: filter.start),
                         weekend: slot % 7 >= 5) {
                        choose(year: month.year, month: month.month, day: day, precision: .day)
                    }.accessibilityIdentifier("hisob.calendar.day.\(day)")
                }
            }
        }
    }

    private func cell(_ text: String, selected: Bool, weekend: Bool = false,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.body).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                .foregroundStyle(selected ? .white : weekend ? HisobStyle.weekend : Color.primary)
                .background(selected ? HisobStyle.buttonGreen : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func choose(year: Int, month: Int, day: Int = 1, precision: LedgerPeriod) {
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else { return }
        filter.start = date
        filter.period = precision
    }
}

struct LedgerLoanStatus: View {
    let remaining: Int64
    var body: some View {
        let closed = remaining == 0
        let tint = closed ? HisobStyle.green : HisobStyle.weekend
        Label(closed ? "Yopilgan" : "Ochiq",
              systemImage: closed ? "checkmark.circle" : "clock")
            .font(.caption.weight(.semibold)).foregroundStyle(tint)
            .padding(.horizontal, 8).padding(.vertical, 4).background(tint.opacity(0.1), in: Capsule())
    }
}

struct LedgerEntryRow: View {
    @EnvironmentObject private var store: LedgerStore
    let entry: LedgerEntry
    var showsOpenLoans = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        let category = store.category(entry.categoryID)
        let incoming = showsOpenLoans ? entry.kind == .expense : entry.kind == .income
        let color = incoming ? HisobStyle.green : HisobStyle.red
        let title = entry.note.isEmpty ? (category?.name ?? "Yozuv") : entry.note
        let loan = store.loan(for: entry)
        let amount = LedgerMoney.text(Decimal(showsOpenLoans ? store.remaining(entry) : entry.amount))
        let sign = showsOpenLoans ? "" : entry.kind == .income ? "+" : "−"
        let amountLabel = Text(sign + amount)
            .font(.body.weight(.semibold)).foregroundStyle(color).monospacedDigit()
            .accessibilityLabel((showsOpenLoans ? "Qoldiq " : sign) + amount + " so‘m")
        HStack(spacing: 8) {
            Image(systemName: category?.symbol ?? "tag").font(.title3)
                .foregroundStyle(color).appIconTarget()
                .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: AppRadius.control))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.body.weight(.medium)).foregroundStyle(HisobStyle.ink).lineLimit(2)
                    .accessibilityLabel(entry.isLoan ? (entry.note.isEmpty ? entry.loanTitle : entry.note + ", " + entry.loanTitle) : title)
                if showsOpenLoans {
                    Text(entry.kind == .expense ? "Menga qaytariladi" : "Men qaytaraman")
                        .font(.caption).foregroundStyle(.secondary)
                    if dynamicTypeSize.isAccessibilitySize { amountLabel }
                } else if let loan {
                    if store.remaining(loan) > 0, let due = loan.dueDay {
                        let date = LedgerDate.label(due, includeYear: due.prefix(4) != loan.day.prefix(4))
                        Text(entry.note.isEmpty ? date : "Qarz · " + date)
                            .font(.caption).foregroundStyle(.secondary)
                            .accessibilityLabel("Qaytarish sanasi " + LedgerDate.label(due))
                    } else if !entry.note.isEmpty {
                        Text("Qarz").font(.caption).foregroundStyle(.secondary)
                    }
                } else if !entry.note.isEmpty || category?.isArchived == true {
                    Text(category?.displayName ?? "Boshqa").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if let loan, !showsOpenLoans || !dynamicTypeSize.isAccessibilitySize {
                LedgerLoanStatus(remaining: store.remaining(loan))
                    .fixedSize(horizontal: true, vertical: false)
            }
            if !showsOpenLoans || !dynamicTypeSize.isAccessibilitySize {
                amountLabel.lineLimit(1).minimumScaleFactor(0.7)
            }
        }.padding(.vertical, 10).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
    }
}

struct LedgerEntryGroups: View {
    let entries: [LedgerEntry]
    var showsOpenLoans = false
    var onOpen: (LedgerEntry) -> Void
    var body: some View {
        let groups = Dictionary(grouping: entries) { showsOpenLoans ? $0.dueDay ?? $0.day : $0.day }
        let today = LedgerDate.key(Date())
        VStack(alignment: .leading, spacing: 20) {
            ForEach(groups.keys.sorted(by: showsOpenLoans ? (<) : (>)), id: \.self) { day in
                VStack(alignment: .leading, spacing: 4) {
                    let prefix = day == today ? "Bugun · " : showsOpenLoans && day < today ? "Muddati o‘tgan · " : ""
                    Text(prefix + LedgerDate.label(day))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(showsOpenLoans && day < today ? HisobStyle.red : Color.secondary).padding(.bottom, 6)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(groups[day] ?? []) { entry in
                        Button { onOpen(entry) } label: { LedgerEntryRow(entry: entry, showsOpenLoans: showsOpenLoans) }.buttonStyle(.plain)
                        Divider().opacity(0.5)
                    }
                }
            }
        }
    }
}

struct LedgerEmptyView: View {
    let title: String
    let message: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "wallet.pass").font(.title3).foregroundStyle(HisobStyle.green)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(message).font(.subheadline).foregroundStyle(.secondary)
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }
}

struct LedgerUndoBar: View {
    @EnvironmentObject private var store: LedgerStore
    @State private var error: String?
    var body: some View {
        Group {
            if let deadline = store.undoDeadline {
                HStack {
                    Text("Yozuv o‘chirildi").font(.subheadline)
                    Spacer()
                    Button("Qaytarish") { if !store.undoDeletion() { error = store.error ?? "Qaytarish muddati tugadi." } }.font(.subheadline.bold())
                }.padding(15).background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    .task(id: deadline) {
                        do { try await Task.sleep(nanoseconds: UInt64(max(0, deadline.timeIntervalSinceNow) * 1_000_000_000)) }
                        catch { return }
                        if store.undoDeadline == deadline { store.clearUndo() }
                    }
            }
        }.ledgerAlert($error)
    }
}

extension View {
    func ledgerAlert(_ error: Binding<String?>) -> some View {
        alert("Hisob", isPresented: Binding(get: { error.wrappedValue != nil }, set: { if !$0 { error.wrappedValue = nil } })) {
            Button("Yopish", role: .cancel) { error.wrappedValue = nil }
        } message: { Text(error.wrappedValue ?? "") }
    }
}
