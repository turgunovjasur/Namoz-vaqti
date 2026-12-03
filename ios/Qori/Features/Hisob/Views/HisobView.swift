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

/// Preserve native segmented-control interaction and apply the Hisob palette locally.
struct LedgerSegments<Value: Hashable>: UIViewRepresentable {
    let title: String
    let choices: [Value]
    @Binding var selection: Value
    let caption: (Value) -> String

    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection, choices: choices) }

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl(items: choices.map(caption))
        control.selectedSegmentTintColor = UIColor(HisobStyle.green)
        let ink = UIColor { $0.userInterfaceStyle == .dark ? .black : .white }
        control.setTitleTextAttributes([.foregroundColor: ink], for: .selected)
        control.accessibilityLabel = title
        control.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.selection = $selection
        control.selectedSegmentIndex = choices.firstIndex(of: selection) ?? UISegmentedControl.noSegment
    }

    final class Coordinator: NSObject {
        var selection: Binding<Value>
        let choices: [Value]

        init(selection: Binding<Value>, choices: [Value]) {
            self.selection = selection
            self.choices = choices
        }

        @objc func changed(_ sender: UISegmentedControl) {
            if choices.indices.contains(sender.selectedSegmentIndex) {
                selection.wrappedValue = choices[sender.selectedSegmentIndex]
            }
        }
    }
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
    @State private var appliedMode: LedgerPeriodMode?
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
                        let showsEntries = filter.showsRecentEntries || (store.periodMode == .salary && filter.period == .month)
                        let entries = store.entries(filter: filter, newestFirst: showsEntries)
                        LedgerPeriodSelector(filter: $filter, isOverview: true)
                        balanceCard(entries: entries)
                        summary(LedgerTotals(entries))
                        if let issue = loanAlerts.issue {
                            Label(issue, systemImage: "bell.badge").font(.footnote).foregroundStyle(.secondary)
                        }
                        Section {
                            if showsEntries {
                                let history = entries.filter { $0.loanID == nil }
                                if history.isEmpty {
                                    if filter.categoryID == nil {
                                        LedgerEmptyView(title: filter.paySelection == nil ? "Bu oyda yozuvlar yo‘q" : "Bu davrda yozuvlar yo‘q", message: "Kirim yoki chiqimni kiritish uchun «Yozuv qo‘shish»ni bosing.")
                                    } else {
                                        LedgerEmptyView(title: "Yozuv topilmadi", message: "Bu kategoriyada yozuv yo‘q. Boshqa kategoriyani tanlang yoki barcha yozuvlarni ko‘ring.")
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
                    NavigationLink { LedgerReportView(initial: filter) } label: {
                        Image(systemName: "chart.bar").appIconTarget()
                    }.accessibilityLabel(filter.reportTitle)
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
            .onAppear { applyMode(); openWidgetEntry() }
            .onChange(of: store.periodMode) { _ in applyMode() }
            .onChange(of: menus.pendingLedgerEntry) { _ in openWidgetEntry() }
            .sheet(item: $editor) { route in LedgerEntrySheet(entry: route.entry) }
            .sheet(isPresented: $settings) { LedgerSettingsView() }
            .sheet(isPresented: $balanceHelp) { balanceBreakdown }
            .tint(HisobStyle.green)
        }
    }
    private func balanceCard(entries: [LedgerEntry]) -> some View {
        let balance = store.closingBalance(for: filter).amount
        var entirePeriod = filter
        entirePeriod.categoryID = nil
        let all = filter.categoryID == nil ? entries : store.entries(filter: entirePeriod, newestFirst: false)
        let planned = LedgerTotals(all).planned
        let available = balance - planned
        return VStack(alignment: .leading, spacing: 6) {
            Text("Sarflash mumkin").font(.subheadline.weight(.medium))
            (Text(LedgerMoney.text(available)).font(.largeTitle.bold()) + Text(" so‘m").font(.title3))
                .monospacedDigit().foregroundStyle(available < 0 ? HisobStyle.red : HisobStyle.green)
                .lineLimit(1).minimumScaleFactor(0.5)
                .accessibilityIdentifier("hisob.available")
            Divider().padding(.top, 6)
            HStack {
                Text("Umumiy qoldiq")
                Spacer()
                Text(LedgerMoney.text(balance) + " so‘m").monospacedDigit().accessibilityIdentifier("hisob.balance")
                Button { balanceHelp = true } label: { Image(systemName: "info.circle").appIconTarget() }
                    .accessibilityLabel("Umumiy qoldiq qanday hisoblanadi?")
            }
            NavigationLink {
                PlannedHistoryLinkDestination(period: entirePeriod)
            } label: {
                HStack {
                    Text("Rejalashtirilgan chiqim")
                    Spacer()
                    Text(LedgerMoney.text(planned) + " so‘m").monospacedDigit()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("hisob.plannedHistory")
        }.font(.subheadline).padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private var balanceBreakdown: some View {
        let closing = store.closingBalance(for: filter)
        let cutoff = closing.date
        let totals = closing.totals
        let month = LedgerMonth(cutoff)
        let day = LedgerDate.calendar.component(.day, from: cutoff)
        let asOf = "\(String(month.year))-yil \(day)-\(LedgerMonth.names[month.month - 1].lowercased()) holatiga"
        return NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Umumiy qoldiq").font(.subheadline)
                        Text(LedgerMoney.text(closing.amount) + " so‘m").font(.title.bold())
                            .foregroundStyle(closing.amount < 0 ? HisobStyle.red : HisobStyle.green)
                            .accessibilityIdentifier("hisob.balance.total")
                    }.padding(.vertical, 6)
                } header: {
                    Text(filter.period == .all ? "Barcha oylar bo‘yicha" : asOf).textCase(nil)
                }.listRowBackground(HisobStyle.mint)
                Section {
                    balanceRow("Boshlang‘ich qoldiq", Decimal(store.state.openingBalance))
                    balanceRow("Jami kirim", totals.income, sign: "+")
                    balanceRow("Jami chiqim", totals.expense, sign: "−")
                    if totals.loanIn > 0 { balanceRow("Qarz bo‘yicha kelgan pul", totals.loanIn, sign: "+") }
                    if totals.loanOut > 0 { balanceRow("Qarz bo‘yicha berilgan pul", totals.loanOut, sign: "−") }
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

    private func applyMode() {
        guard appliedMode != store.periodMode else { return }
        appliedMode = store.periodMode
        filter = store.defaultFilter
    }

    private func openWidgetEntry() {
        guard menus.pendingLedgerEntry, menus.preferences.contains(.hisob) else { return }
        menus.pendingLedgerEntry = false
        if store.isAvailable { editor = .init() }
    }
    private func summary(_ total: LedgerTotals) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                summaryValue("Kirim", total.income, sign: "+", color: HisobStyle.green)
                Spacer(minLength: 12)
                summaryValue("Chiqim", total.expense, sign: "−", color: HisobStyle.red)
            }
            VStack(alignment: .leading, spacing: 4) {
                summaryValue("Kirim", total.income, sign: "+", color: HisobStyle.green)
                summaryValue("Chiqim", total.expense, sign: "−", color: HisobStyle.red)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryValue(_ title: String, _ amount: Decimal, sign: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Text(title).foregroundStyle(.secondary)
            Text((amount == 0 ? "" : sign) + LedgerMoney.text(amount))
                .fontWeight(.semibold).monospacedDigit().foregroundStyle(color)
        }.font(.subheadline).fixedSize(horizontal: true, vertical: false)
    }
}

struct LedgerPeriodSelector: View {
    @EnvironmentObject private var store: LedgerStore
    @Binding var filter: LedgerFilter
    var isReport = false
    var isOverview = false
    var showsCategory = true
    var entryCount: Int?
    @State private var showingFilter = false
    private var cycle: LedgerPayCycle? { store.cycle(for: filter.paySelection) }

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
                        Text(filter.paySelection == nil ? filter.title : cycle?.title ?? "Oylik davri").font(.headline)
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                    }.frame(minHeight: AppControl.minimumHeight)
                }.accessibilityIdentifier("hisob.month")
                    .accessibilityHint(showsCategory ? "Davr yoki kategoriyani tanlash" : "Davrni tanlash")
                Spacer(minLength: 0)
                if filter.period != .range && filter.period != .all { arrow(1) }
            }
            if let entryCount {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        if let historyCaption {
                            Text(historyCaption)
                            Text("·").accessibilityHidden(true)
                        }
                        Text("\(entryCount) ta yozuv")
                    }.fixedSize(horizontal: true, vertical: false)
                    VStack(spacing: 2) {
                        if let historyCaption { Text(historyCaption) }
                        Text("\(entryCount) ta yozuv")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(.bottom, 6)
            } else if filter.paySelection != nil {
                Text(cycle?.dateCaption ?? "Birinchi oylik hali kiritilmagan")
                    .font(.caption).foregroundStyle(.secondary).padding(.bottom, 6)
            }
            if showsCategory, let id = filter.categoryID, let category = store.category(id) {
                Text(category.displayName).font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.horizontal, 4).padding(.bottom, showsCategory && filter.categoryID != nil ? 6 : 0)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
            .foregroundStyle(HisobStyle.ink)
            .sheet(isPresented: $showingFilter) {
                LedgerFilterSheet(initial: filter, isReport: isReport, showsCategory: showsCategory) { filter = $0 }
            }
    }

    private var historyCaption: String? {
        guard filter.paySelection != nil else { return nil }
        guard let cycle else { return "Birinchi oylik hali kiritilmagan" }
        guard let end = cycle.lastDay, let start = LedgerDate.date(cycle.firstDay),
              cycle.firstDay.prefix(4) == cycle.id.prefix(4),
              (0...12).contains(LedgerDate.calendar.dateComponents([.month], from: start, to: end).month ?? -1),
              end > start else { return cycle.dateCaption }
        return LedgerDate.label(cycle.firstDay, includeYear: false) + " – " +
            LedgerDate.label(LedgerDate.key(end), includeYear: false)
    }

    private func arrow(_ step: Int) -> some View {
        ZStack {
            if let target = adjacentPeriod(step) {
                Button {
                    InputKeyboard.dismiss()
                    filter = target
                } label: {
                    Image(systemName: step < 0 ? "chevron.left" : "chevron.right").appIconTarget()
                }
                .accessibilityLabel((step < 0 ? "Oldingi " : "Keyingi ") +
                                    (filter.period == .day ? "kun" : filter.period.rawValue.lowercased()))
            }
        }
        .frame(width: AppControl.minimumHeight)
    }

    private func adjacentPeriod(_ step: Int) -> LedgerFilter? {
        if isOverview && store.periodMode == .salary && filter.period == .month {
            return store.adjacentSalaryOverviewMonth(from: filter, step: step)
        }
        var target = filter
        if let selection = filter.paySelection {
            let cycles = store.payCycles
            let index: Int
            if let cycleID = cycle?.id, let currentIndex = cycles.firstIndex(where: { $0.id == cycleID }) {
                index = currentIndex + step
            } else if selection == .current && step > 0 {
                // Before the first salary, the next period is the first recorded cycle.
                index = 0
            } else {
                return nil
            }
            guard cycles.indices.contains(index) else { return nil }
            let id = cycles[index].id
            target.paySelection = id == store.cycle(for: .current)?.id ? .current : .month(id)
        } else {
            target.shift(by: step)
            guard target.start != filter.start else { return nil }
        }
        return target
    }
}

struct LedgerFilterSheet: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var draft: LedgerFilter
    @State private var isRange: Bool
    @State private var hasRangeDraft: Bool
    @State private var rangeStart: Date
    @State private var rangeEnd: Date
    let apply: (LedgerFilter) -> Void

    let isReport: Bool
    let showsCategory: Bool
    @State private var calendarExpanded = false

    init(initial: LedgerFilter, isReport: Bool = false, showsCategory: Bool = true, apply: @escaping (LedgerFilter) -> Void) {
        self.isReport = isReport
        self.showsCategory = showsCategory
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
                    if draft.paySelection != nil {
                        salaryPeriodRow
                    } else {
                        Button {
                            calendarExpanded.toggle()
                        } label: {
                            periodRow(title: isRange ? rangeTitle : draft.title,
                                      detail: isRange || draft.period != .month ? nil : spanLabel,
                                      symbol: calendarExpanded ? "chevron.up" : "chevron.down")
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("hisob.choosePeriod")
                        if calendarExpanded {
                            HStack(spacing: 2) {
                                modeButton("Kalendar", range: false)
                                modeButton("Sana oralig‘i", range: true)
                            }.padding(2).background(.quaternary, in: RoundedRectangle(cornerRadius: AppRadius.control))
                            if isRange {
                                VStack(spacing: 8) {
                                    DatePicker("Boshlanish sanasi", selection: Binding(get: { rangeStart }, set: {
                                        rangeStart = $0
                                        rangeEnd = max(rangeEnd, $0)
                                    }), displayedComponents: .date)
                                        .accessibilityIdentifier("hisob.range.start")
                                    Divider()
                                    DatePicker("Tugash sanasi", selection: $rangeEnd,
                                               in: LedgerDate.calendar.startOfDay(for: rangeStart)..., displayedComponents: .date)
                                        .accessibilityIdentifier("hisob.range.end")
                                }.padding(14).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                                    .environment(\.locale, Locale(identifier: "uz_Latn_UZ"))
                                    .environment(\.calendar, LedgerDate.calendar)
                                LedgerRangeCalendar(start: $rangeStart, end: $rangeEnd)
                            } else {
                                LedgerDateGrid(filter: $draft)
                            }
                        }
                    }
                    if showsCategory {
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
                    if hasCustomFilter {
                        Button("Filtrlarni tozalash") {
                            var cleared = store.defaultFilter
                            if !showsCategory { cleared.categoryID = draft.categoryID }
                            apply(cleared)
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
            .presentationDetents(textSize.isAccessibilitySize || calendarExpanded ? [.large] : [.medium, .large])
    }

    private var hasCustomFilter: Bool {
        if showsCategory && draft.categoryID != nil { return true }
        if store.periodMode == .salary { return draft.paySelection != .current }
        return isRange || draft.period != .month || LedgerMonth(draft.start) != LedgerMonth()
    }

    private var rangeTitle: String {
        LedgerFilter(period: .range, start: rangeStart, end: rangeEnd).title
    }

    private var salaryPeriodRow: some View {
        let current = store.cycle(for: .current)
        let selected = store.cycle(for: draft.paySelection)
        return Menu {
            ForEach(store.payCycles.reversed()) { cycle in
                Button {
                    draft.paySelection = cycle == current ? .current : .month(cycle.id)
                } label: {
                    if selected == cycle { Label(cycle.title, systemImage: "checkmark") }
                    else { Text(cycle.title) }
                }
            }
            if isReport {
                Button("Kalendar sanalarini tanlash") {
                    draft.start = selected.flatMap { LedgerDate.date($0.id + "-01") } ?? Date()
                    draft.paySelection = nil
                    draft.period = .month
                    isRange = false
                    calendarExpanded = true
                }
            }
        } label: {
            periodRow(title: selected?.title ?? "Oylik hali kiritilmagan",
                      detail: selected?.dateCaption ?? "Birinchi oylikni kirimga yozsangiz, davr shu kundan boshlanadi.",
                      symbol: store.payCycles.isEmpty && !isReport ? nil : "chevron.down")
        }
        .buttonStyle(.plain)
        .disabled(store.payCycles.isEmpty && !isReport)
        .accessibilityIdentifier("hisob.choosePeriod")
    }

    private func periodRow(title: String, detail: String?, symbol: String?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text("Davr").foregroundStyle(HisobStyle.ink)
                Spacer()
                Text(title).foregroundStyle(HisobStyle.green).multilineTextAlignment(.trailing)
                if let symbol { Image(systemName: symbol).font(.caption).foregroundStyle(HisobStyle.green) }
            }
            if let detail { Text(detail).font(.footnote).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        .contentShape(Rectangle())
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

private struct LedgerRangeCalendar: View {
    @Binding var start: Date
    @Binding var end: Date
    @State private var month: LedgerMonth
    @State private var choosingEnd = false
    private let calendar = LedgerDate.calendar

    init(start: Binding<Date>, end: Binding<Date>) {
        _start = start
        _end = end
        _month = State(initialValue: LedgerMonth(start.wrappedValue))
    }

    var body: some View {
        let first = calendar.date(from: DateComponents(year: month.year, month: month.month, day: 1))!
        let padding = (calendar.component(.weekday, from: first) + 5) % 7
        let count = calendar.range(of: .day, in: .month, for: first)!.count
        VStack {
            HStack {
                monthButton(-1)
                Spacer()
                Text(month.title).font(.headline)
                Spacer()
                monthButton(1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 3) {
                ForEach(["Du", "Se", "Cho", "Pa", "Ju", "Sha", "Ya"], id: \.self) {
                    Text($0).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(0..<(padding + count), id: \.self) { slot in
                    if slot < padding { Color.clear.accessibilityHidden(true) }
                    else {
                        let day = calendar.date(byAdding: .day, value: slot - padding, to: first)!
                        let inside = calendar.startOfDay(for: start)...calendar.startOfDay(for: end)
                        let endpoint = calendar.isDate(day, inSameDayAs: start) || calendar.isDate(day, inSameDayAs: end)
                        Button {
                            if choosingEnd {
                                let anchor = start
                                start = min(anchor, day)
                                end = max(anchor, day)
                            } else { start = day; end = day }
                            choosingEnd.toggle()
                        } label: {
                            Text(String(slot - padding + 1)).monospacedDigit()
                                .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                                .foregroundStyle(endpoint ? .white : .primary)
                                .background(endpoint ? HisobStyle.buttonGreen : inside.contains(day) ? HisobStyle.green.opacity(0.17) : .clear,
                                            in: RoundedRectangle(cornerRadius: 6))
                        }.buttonStyle(.plain).accessibilityLabel(LedgerDate.label(LedgerDate.key(day)))
                            .accessibilityAddTraits(inside.contains(day) ? .isSelected : [])
                    }
                }
            }
        }.padding(8).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
            .onChange(of: start) { month = LedgerMonth($0) }
    }

    private func monthButton(_ step: Int) -> some View {
        Button { month = month.shifted(by: step) } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right").appIconTarget()
        }.accessibilityLabel(step < 0 ? "Oldingi oy" : "Keyingi oy").disabled(month.shifted(by: step) == month)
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

private struct LedgerStatusBadge: View {
    let title: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(title)
        }
            .font(.caption.weight(.semibold)).foregroundStyle(tint)
            .padding(.horizontal, 8).padding(.vertical, 4).background(tint.opacity(0.1), in: Capsule())
    }
}

struct LedgerLoanStatus: View {
    let state: LedgerLoanState
    var body: some View {
        LedgerStatusBadge(title: state.rawValue,
                          symbol: state == .closed ? "checkmark.circle" : "clock",
                          tint: state == .closed ? HisobStyle.green : HisobStyle.weekend)
    }
}

struct LedgerEntryRow: View {
    @EnvironmentObject private var store: LedgerStore
    let entry: LedgerEntry
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        let category = store.category(entry.categoryID)
        let incoming = entry.kind == .income
        let color = incoming ? HisobStyle.green : HisobStyle.red
        let title = entry.note.isEmpty ? (entry.isLoan ? entry.loanTitle : category?.name ?? "Yozuv") : entry.note
        let loan = store.loan(for: entry)
        let stackStatus = dynamicTypeSize.isAccessibilitySize && (loan != nil || entry.isPlanned)
        let amount = LedgerMoney.text(Decimal(entry.amount))
        let sign = entry.kind == .income ? "+" : "−"
        let amountLabel = Text(sign + amount)
            .font(.body.weight(.semibold)).foregroundStyle(color).monospacedDigit()
            .accessibilityLabel(sign + amount + " so‘m")
        HStack(spacing: 8) {
            Image(systemName: category?.symbol ?? "tag").font(.body.weight(.medium))
                .frame(width: 32, height: 32).foregroundStyle(color)
                .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.body.weight(.medium)).foregroundStyle(HisobStyle.ink).lineLimit(2)
                    .accessibilityLabel(entry.isLoan ? (entry.note.isEmpty ? entry.loanTitle : entry.note + ", " + entry.loanTitle) : title)
                if let loan {
                    if store.remaining(loan) > 0, let due = loan.dueDay {
                        let date = LedgerDate.label(due, includeYear: due.prefix(4) != loan.day.prefix(4))
                        Text("Qaytarish muddati · " + date)
                            .font(.caption).foregroundStyle(.secondary)
                            .accessibilityLabel("Qaytarish sanasi " + LedgerDate.label(due))
                    } else if !entry.note.isEmpty {
                        Text("Qarz").font(.caption).foregroundStyle(.secondary)
                    }
                } else if !entry.note.isEmpty || category?.isArchived == true {
                    Text(category?.displayName ?? "Boshqa").font(.caption).foregroundStyle(.secondary)
                }
                if stackStatus {
                    statusBadge(loan: loan)
                    amountLabel
                }
            }
            Spacer(minLength: 0)
            if !stackStatus {
                statusBadge(loan: loan)
                    .fixedSize()
                amountLabel.lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
            }
        }.padding(.vertical, 9).frame(minHeight: 52).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func statusBadge(loan: LedgerEntry?) -> some View {
        if entry.isPlanned {
            LedgerStatusBadge(title: "Rejalashtirilgan", symbol: "clock", tint: HisobStyle.weekend)
        } else if let loan {
            LedgerLoanStatus(state: .init(amount: loan.amount, remaining: store.remaining(loan)))
        }
    }
}

struct LedgerEntryGroups: View {
    let entries: [LedgerEntry]
    var onOpen: (LedgerEntry) -> Void
    static func heading(for day: String) -> String {
        let prefix = day == LedgerDate.key(Date()) ? "Bugun · " : ""
        return prefix + LedgerDate.label(day)
    }

    var body: some View {
        let groups = Dictionary(grouping: entries) { $0.day }
        VStack(alignment: .leading, spacing: 20) {
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                VStack(alignment: .leading, spacing: 4) {
                    let rows = groups[day] ?? []
                    Text(Self.heading(for: day))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.secondary).padding(.bottom, 6)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        ForEach(rows) { entry in
                            if entry.id != rows.first?.id { Divider().padding(.leading, 40) }
                            Button { onOpen(entry) } label: { LedgerEntryRow(entry: entry) }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 12)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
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
                    Label("Yozuv o‘chirildi", systemImage: "checkmark.circle").font(.subheadline)
                    Spacer()
                    Button("Tiklash") { if !store.undoDeletion() { error = store.error ?? "Yozuvni tiklash uchun berilgan 10 soniya o‘tdi." } }.font(.subheadline.bold())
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
        alert("Amalni bajarib bo‘lmadi", isPresented: Binding(get: { error.wrappedValue != nil }, set: { if !$0 { error.wrappedValue = nil } })) {
            Button("Yopish", role: .cancel) { error.wrappedValue = nil }
        } message: { Text(error.wrappedValue ?? "") }
    }
}
