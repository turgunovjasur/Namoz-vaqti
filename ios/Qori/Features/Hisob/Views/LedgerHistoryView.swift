import SwiftUI

struct PlannedHistoryLinkDestination: View {
    @State private var period: LedgerFilter

    init(period: LedgerFilter) { _period = State(initialValue: period) }

    var body: some View { LedgerHistoryView(filter: $period, plannedOnly: true) }
}

struct LedgerHistoryView: View {
    @EnvironmentObject private var store: LedgerStore
    @Binding var filter: LedgerFilter
    @State private var options = HistoryOptions()
    @State private var showingFilters = false
    @State private var lastPeriod: LedgerFilter?
    @State private var query = ""
    @State private var isSearching = false
    @State private var focusSearchOnOpen = false
    @State private var editor: LedgerEditorRoute?

    init(filter: Binding<LedgerFilter>, plannedOnly: Bool = false) {
        _filter = filter
        _options = State(initialValue: HistoryOptions(type: plannedOnly ? .planned : .all))
    }

    var body: some View {
        let periodEntries = store.historyEntries(filter: periodOnly)
        let totals = LedgerTotals(periodEntries)
        let results = options.entries(in: store, period: filter, query: query)
        let groups = Dictionary(grouping: results, by: \.day)
        let days = groups.keys.sorted(by: >)
        List {
            if results.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        if query.isEmpty {
                            LedgerEmptyView(title: "Yozuv topilmadi", message: "Boshqa davr, kategoriya yoki yozuv turini tanlang.")
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: "magnifyingglass").font(.largeTitle)
                                    .foregroundStyle(HisobStyle.green).padding(15)
                                    .background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: 16))
                                    .accessibilityHidden(true)
                                Text("Yozuv topilmadi").font(.title3.bold())
                                Text("Boshqa izoh yoki kategoriya nomini qidiring.").foregroundStyle(.secondary)
                                Button("Qidiruvni tozalash") { query = "" }.buttonStyle(.bordered)
                            }.multilineTextAlignment(.center).padding(.vertical, 32).frame(maxWidth: .infinity)
                        }
                    }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                } header: {
                    summary(totals, results: results)
                        .listRowInsets(EdgeInsets())
                }
            }
            ForEach(days, id: \.self) { day in
                Section {
                    ForEach(groups[day] ?? []) { entry in
                        Button {
                            InputKeyboard.dismiss()
                            editor = .init(entry: entry)
                        } label: { LedgerEntryRow(entry: entry) }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                        .listRowBackground(Palette.card)
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 12) {
                        if day == days.first { summary(totals, results: results) }
                        Text(LedgerEntryGroups.heading(for: day))
                            .font(.subheadline.weight(.semibold)).textCase(nil)
                            .foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
                            .padding(.leading, 12)
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 6, trailing: 0))
                }
            }
        }.listStyle(.insetGrouped).groupedPageSpacing()
            .scrollContentBackground(.hidden).background(Palette.paper)
            .scrollDismissesKeyboard(.interactively)
            .menuHeader("Yozuvlar tarixi", showsTitle: !isSearching)
            .toolbar(.visible, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .navigationBarBackButtonHidden(isSearching)
            .toolbar {
                if !isSearching {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button { showingFilters = true } label: {
                            Image(systemName: activeLabel.isEmpty ? "slider.horizontal.3" : "line.3.horizontal.decrease.circle.fill")
                        }.accessibilityLabel("Filtrlar").accessibilityIdentifier("hisob.historyFilters")
                    }
                }
                if isSearching {
                    ToolbarItem(placement: .principal) {
                        HistorySearchField(query: $query, focusOnOpen: $focusSearchOnOpen, placeholder: "Izoh yoki kategoriya")
                            .frame(minWidth: 150, maxWidth: .infinity, minHeight: 36)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if isSearching {
                        Button("Bekor qilish") {
                            query = ""
                            isSearching = false
                        }
                    } else {
                        Button {
                            focusSearchOnOpen = true
                            isSearching = true
                        } label: {
                            Label("Qidirish", systemImage: "magnifyingglass")
                        }
                        .accessibilityIdentifier("hisob.search")
                    }
                }
            }
            .sheet(isPresented: $showingFilters) {
                HistoryFilterSheet(period: filter, options: options, selectedPeriod: selectedPeriod, query: query) { period, newOptions in
                    if filter.period != .all && filter.period != .range { lastPeriod = periodOnly }
                    filter = period
                    options = newOptions
                }
            }
            .sheet(item: $editor) { LedgerEntrySheet(entry: $0.entry) }
            .safeAreaInset(edge: .bottom) { LedgerUndoBar().padding(.horizontal, AppSpacing.pageInset) }
            .tint(HisobStyle.green)
    }

    private func summary(_ totals: LedgerTotals, results: [LedgerEntry]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            LedgerPeriodSelector(filter: $filter, showsCategory: false, entryCount: options.type == .planned ? nil : results.count)
            if options.type != .planned {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Davr jami").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    total(.income, totals.income)
                    Divider()
                    total(.expense, totals.expense)
                }.padding(12).background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.card))
            }
            if !activeLabel.isEmpty {
                Button { clearFilters() } label: {
                    HStack(spacing: 5) {
                        Text(activeLabel)
                        Image(systemName: "xmark.circle.fill")
                    }.font(.footnote).padding(.horizontal, 10).padding(.vertical, 5)
                        .background(HisobStyle.green.opacity(0.1), in: Capsule())
                }.accessibilityLabel("Filtrlarni tozalash: " + activeLabel)
            }
            if options.type == .planned {
                let amount = LedgerMoney.text(LedgerTotals(results).planned) + " so‘m"
                LabeledContent("\(results.count) ta reja", value: amount)
                    .foregroundStyle(HisobStyle.ink).font(.headline).monospacedDigit().padding(12)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(results.count) ta reja").accessibilityValue(amount)
                    .accessibilityIdentifier("hisob.plannedTotal")
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
            }
        }
        .font(.body).foregroundStyle(HisobStyle.ink).textCase(nil).buttonStyle(.borderless)
        .accessibilityRemoveTraits(.isHeader)
    }

    private var periodOnly: LedgerFilter {
        var period = filter
        period.categoryID = nil
        return period
    }

    private var selectedPeriod: LedgerFilter {
        if filter.period != .all && filter.period != .range { return periodOnly }
        return lastPeriod ?? store.defaultFilter
    }

    private var activeLabel: String {
        var parts: [String] = []
        if filter.period == .all || filter.period == .range { parts.append(filter.period.rawValue) }
        if let direction = options.direction { parts.append(direction.title) }
        if options.type == .loan, let state = options.loanState {
            parts.append(state.rawValue + " qarzlar")
        } else if options.type != .all { parts.append(options.type.rawValue) }
        if let id = filter.categoryID, let category = store.category(id) { parts.append(category.displayName) }
        return parts.joined(separator: " · ")
    }

    private func clearFilters() {
        filter = selectedPeriod
        options = HistoryOptions()
    }

    private func total(_ kind: LedgerKind, _ amount: Decimal) -> some View {
        HStack(spacing: 5) {
            Image(systemName: kind == .income ? "arrow.down.circle" : "arrow.up.circle").foregroundStyle(kind == .income ? HisobStyle.green : HisobStyle.red)
            Text(kind.title).foregroundStyle(.secondary)
                .accessibilityIdentifier("hisob.totalTitle." + kind.rawValue)
            Spacer()
            let sign = amount == 0 ? "" : (kind == .income ? "+" : "−")
            Text(sign + LedgerMoney.text(amount) + " so‘m")
                .fontWeight(.semibold).monospacedDigit()
                .foregroundStyle(kind == .income ? HisobStyle.green : HisobStyle.red)
                .accessibilityLabel(LedgerMoney.text(amount) + " so‘m")
                .accessibilityIdentifier("hisob.total." + kind.rawValue)
        }.font(.subheadline)
    }
}

private enum HistoryEntryType: String, CaseIterable {
    case all = "Barchasi", ordinary = "Oddiy", planned = "Rejalashtirilgan", loan = "Qarz"

    var symbol: String {
        switch self {
        case .all: return "square.stack"
        case .ordinary: return "list.bullet.rectangle"
        case .planned: return "clock"
        case .loan: return "arrow.left.arrow.right"
        }
    }
}

private struct HistoryOptions {
    var direction: LedgerKind?
    var type = HistoryEntryType.all
    var loanState: LedgerLoanState?

    @MainActor
    func entries(in store: LedgerStore, period: LedgerFilter, query: String) -> [LedgerEntry] {
        store.historyEntries(filter: period, kind: direction, query: query).filter { matches($0, store: store) }
    }

    @MainActor
    private func matches(_ entry: LedgerEntry, store: LedgerStore) -> Bool {
        switch type {
        case .all: return true
        case .ordinary: return !entry.isLoan && !entry.isPlanned
        case .planned: return entry.isPlanned
        case .loan:
            return entry.isLoan && (loanState == nil || loanState == LedgerLoanState(amount: entry.amount, remaining: store.remaining(entry)))
        }
    }
}

private struct HistoryFilterSheet: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var draft: LedgerFilter
    @State private var options: HistoryOptions
    let selectedPeriod: LedgerFilter
    let query: String
    let apply: (LedgerFilter, HistoryOptions) -> Void

    init(period: LedgerFilter, options: HistoryOptions, selectedPeriod: LedgerFilter, query: String,
         apply: @escaping (LedgerFilter, HistoryOptions) -> Void) {
        _draft = State(initialValue: period)
        _options = State(initialValue: options)
        self.query = query
        self.selectedPeriod = selectedPeriod
        self.apply = apply
    }

    private func periodTitle(_ period: LedgerFilter) -> String {
        if let selection = period.paySelection { return store.cycle(for: selection)?.title ?? "Oylik davri" }
        return period.title
    }

    private var categories: [LedgerCategory] {
        LedgerKind.allCases.filter { options.direction == nil || $0 == options.direction }
            .flatMap { store.categories($0, includeArchived: true) }
            .filter { (options.type == .all || !$0.isLoan) && (options.type != .planned || $0.kind == .expense) }
    }

    private func choosePeriod(_ period: LedgerFilter) {
        let category = draft.categoryID
        draft = period
        draft.categoryID = category
    }

    var body: some View {
        let count = options.entries(in: store, period: draft, query: query).count
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(spacing: 0) {
                        Menu {
                            Button(periodTitle(selectedPeriod)) { choosePeriod(selectedPeriod) }
                            Button("Barcha davrlar") { choosePeriod(LedgerFilter(period: .all)) }
                            Button("Sana oralig‘i") {
                                let cycle = store.cycle(for: selectedPeriod.paySelection)
                                let start = cycle.flatMap { LedgerDate.date($0.firstDay) } ?? selectedPeriod.days.lowerBound
                                let end = cycle.map { $0.lastDay ?? Date() } ?? selectedPeriod.days.upperBound
                                choosePeriod(LedgerFilter(period: .range, start: start, end: max(start, end)))
                            }
                        } label: { row("Davr", periodTitle(draft), icon: "calendar") }
                        .accessibilityIdentifier("hisob.historyPeriod")
                        if draft.period == .range {
                            DatePicker("Boshlanish sanasi", selection: $draft.start, displayedComponents: .date)
                                .onChange(of: draft.start) { draft.end = max($0, draft.end) }
                            DatePicker("Tugash sanasi", selection: $draft.end, in: draft.start..., displayedComponents: .date)
                        }
                    }
                    .padding(.horizontal, 12)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Yo‘nalish").font(.headline)
                        LedgerSegments(title: "Yo‘nalish", choices: [nil, .income, .expense], selection: $options.direction) {
                            $0?.title ?? "Barchasi"
                        }.frame(minHeight: 36)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Yozuv turi").font(.headline)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8),
                                                 count: textSize.isAccessibilitySize ? 1 : 2), spacing: 8) {
                            ForEach(HistoryEntryType.allCases, id: \.self) { type in
                                typeButton(type)
                            }
                        }
                    }
                    Group {
                        if options.type == .loan {
                            Menu {
                                Button("Barchasi") { options.loanState = nil }
                                ForEach(LedgerLoanState.allCases, id: \.self) { state in
                                    Button(state.rawValue) { options.loanState = state }
                                }
                            } label: { row("Qarz holati", options.loanState?.rawValue ?? "Barchasi", icon: "checkmark.circle") }
                            .accessibilityIdentifier("hisob.historyLoanState")
                        } else {
                            Menu {
                                Button("Barchasi") { draft.categoryID = nil }
                                ForEach([LedgerKind.income, .expense]) { kind in
                                    let items = categories.filter { $0.kind == kind }
                                    if !items.isEmpty {
                                        Section(kind.title) {
                                            ForEach(items) { category in
                                                Button(category.displayName) { draft.categoryID = category.id }
                                            }
                                        }
                                    }
                                }
                            } label: { row("Kategoriya", draft.categoryID.flatMap(store.category)?.displayName ?? "Barchasi", icon: "tag") }
                        }
                    }.padding(.horizontal, 12)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                }.padding(AppSpacing.pageInset)
            }
            .background(Palette.paper)
            .formHeader("Filtrlar")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Yopish")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Tozalash") {
                        draft = selectedPeriod
                        options = HistoryOptions()
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("\(count) ta yozuvni ko‘rsatish") {
                    apply(draft, options)
                    dismiss()
                }.buttonStyle(AppPrimaryButtonStyle())
                    .accessibilityIdentifier("hisob.showResults")
                    .padding(.horizontal, AppSpacing.pageInset).padding(.vertical, 8)
                    .background(Palette.paper)
            }
        }
        .onChange(of: options.type) { type in
            if type != .loan { options.loanState = nil }
            if type == .planned && options.direction == .income { options.direction = .expense }
            clearIncompatibleCategory()
        }
        .onChange(of: options.direction) { kind in
            if kind == .income && options.type == .planned { options.type = .all }
            clearIncompatibleCategory()
        }
        .presentationDragIndicator(.visible)
        .presentationDetents(textSize.isAccessibilitySize || draft.period == .range ? [.large] : [.height(505), .large])
        .environment(\.locale, Locale(identifier: "uz_Latn_UZ"))
        .tint(HisobStyle.green)
    }

    private func clearIncompatibleCategory() {
        if options.type == .loan || !categories.contains(where: { $0.id == draft.categoryID }) { draft.categoryID = nil }
    }

    private func typeButton(_ type: HistoryEntryType) -> some View {
        let selected = options.type == type
        return Button {
            options.type = type
        } label: {
            HStack(spacing: 5) {
                Image(systemName: type.symbol).accessibilityHidden(true)
                Text(type.rawValue).font(.subheadline.weight(.medium))
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark").font(.caption.bold()).accessibilityHidden(true)
                }
            }.padding(.horizontal, 12).frame(minHeight: AppControl.minimumHeight)
                .foregroundStyle(selected ? HisobStyle.green : HisobStyle.ink)
                .background(selected ? HisobStyle.green.opacity(0.11) : .clear,
                            in: RoundedRectangle(cornerRadius: AppRadius.control))
                .overlay(RoundedRectangle(cornerRadius: AppRadius.control)
                    .strokeBorder(selected ? HisobStyle.green : Color.secondary.opacity(0.35)))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func row(_ title: String, _ value: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).frame(width: 22).accessibilityHidden(true)
            Text(title)
            Spacer(minLength: 4)
            Text(value).fontWeight(.medium).multilineTextAlignment(.trailing)
            Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary).accessibilityHidden(true)
        }.foregroundStyle(HisobStyle.ink).padding(.vertical, 8)
            .frame(minHeight: 48).contentShape(Rectangle())
    }
}

private struct HistorySearchField: UIViewRepresentable {
    @Binding var query: String
    @Binding var focusOnOpen: Bool
    let placeholder: String

    final class Field: UITextField {
        var requestInitialFocus: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.window != nil else { return }
                    self.requestInitialFocus?()
                }
            }
        }
    }

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.requestInitialFocus = { [weak field] in
            if focusOnOpen, field?.becomeFirstResponder() == true { focusOnOpen = false }
        }
        field.placeholder = placeholder
        field.accessibilityIdentifier = "hisob.searchField"
        field.borderStyle = .roundedRect
        field.clearButtonMode = .whileEditing
        field.returnKeyType = .search
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.addAction(UIAction { [weak field] _ in query = field?.text ?? "" }, for: .editingChanged)
        field.addAction(UIAction { [weak field] _ in field?.resignFirstResponder() }, for: .editingDidEndOnExit)
        return field
    }

    func updateUIView(_ field: Field, context: Context) {
        if field.text != query { field.text = query }
    }
}

struct LedgerReportView: View {
    @EnvironmentObject private var store: LedgerStore
    @State private var filter: LedgerFilter
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var showPeriod = false

    init(initial: LedgerFilter) {
        _filter = State(initialValue: initial)
    }

    var body: some View {
        let entries = store.entries(filter: filter, newestFirst: false)
        let total = LedgerTotals(entries)
        let categories = store.expenseCategories(entries: entries)
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                LedgerPeriodSelector(filter: $filter, isReport: true)
                VStack(spacing: 12) {
                    reportRow("Kirim", total.income, "arrow.down.left", color: HisobStyle.green)
                    Divider()
                    reportRow("Chiqim", total.expense, "arrow.up.right", color: HisobStyle.red)
                    Divider()
                    reportRow("Qarzlar farqi", total.loanDifference, "arrow.left.arrow.right", color: HisobStyle.loanColor(total.loanDifference), signed: true)
                    Divider()
                    reportRow(filter.differenceTitle, total.difference, "equal")
                }.padding(18).background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.card))
                Text("Xarajatlar tarkibi").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                if categories.isEmpty {
                    LedgerEmptyView(title: "Tanlangan davrda xarajat topilmadi", message: "Xarajatlarni ko‘rish uchun boshqa davr yoki kategoriyani tanlang.")
                } else {
                    let layout = textSize.isAccessibilitySize || categories.count > 3
                        ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 16))
                    layout {
                        expenseChart(categories, total: total.expense)
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(categories) { item in
                                if item.id != categories.first?.id { Divider() }
                                categoryRow(item, total: total.expense)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.padding(14).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))

                }
            }.padding(AppSpacing.pageInset)
        }.background(Palette.paper).menuHeader(filter.reportTitle)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    ShareLink(item: reportText(total, categories: categories)) {
                        Image(systemName: "square.and.arrow.up")
                    }.accessibilityLabel("Hisobotni ulashish")
                    Button { showPeriod = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("Hisobot filtrlari")
                }
            }
            .sheet(isPresented: $showPeriod) {
                LedgerFilterSheet(initial: filter, isReport: true) { filter = $0 }
            }
            .toolbar(.visible, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .tint(HisobStyle.green)
    }
    private func reportText(_ total: LedgerTotals, categories: [LedgerCategoryTotal]) -> String {
        let period = store.cycle(for: filter.paySelection)?.title ?? filter.title
        var lines = [period]
        if let id = filter.categoryID, let category = store.category(id) { lines.append(category.displayName) }
        for (label, amount) in [("Kirim", total.income), ("Chiqim", total.expense),
                                ("Qarzlar farqi", total.loanDifference), (filter.differenceTitle, total.difference)] {
            lines.append(label + "  " + LedgerMoney.text(amount) + " so‘m")
        }
        lines += categories.map { $0.category.displayName + "  " + LedgerMoney.text($0.amount) + " so‘m" }
        return lines.joined(separator: "\n")
    }
    private func categoryRow(_ item: LedgerCategoryTotal, total: Decimal) -> some View {
        let fraction = NSDecimalNumber(decimal: item.amount / total).doubleValue
        let percent = fraction < 0.01 ? "<1%" : "\(Int((fraction * 100).rounded()))%"
        return HStack(alignment: .top, spacing: 8) {
            Circle().fill(categoryColor(item.id)).frame(width: 9, height: 9).padding(.top, 5)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.category.displayName).font(.subheadline.weight(.semibold))
                Text(percent).font(.caption).foregroundStyle(.secondary)
                Text(LedgerMoney.text(item.amount) + " so‘m").font(.footnote).monospacedDigit()
            }
        }.padding(.vertical, 8).accessibilityElement(children: .combine)
    }
    private func categoryColor(_ id: String) -> Color {
        // Stable category order keeps the same color when the selected month changes.
        let palette: [Color] = [
            Color(red: 0.80, green: 0.28, blue: 0.24),
            Color(red: 0.22, green: 0.42, blue: 0.74),
            Color(red: 0.78, green: 0.53, blue: 0.12),
            Color(red: 0.52, green: 0.35, blue: 0.69),
            Color(red: 0.12, green: 0.52, blue: 0.52),
            Color(red: 0.71, green: 0.32, blue: 0.48),
            Color(red: 0.43, green: 0.52, blue: 0.22),
            Color(red: 0.38, green: 0.43, blue: 0.51)
        ]
        let index = store.categories(.expense, includeArchived: true).firstIndex { $0.id == id } ?? 0
        return palette[index % palette.count]
    }
    private func expenseChart(_ categories: [LedgerCategoryTotal], total: Decimal) -> some View {
        ZStack {
            ForEach(LedgerExpenseSlice.make(categories)) { slice in
                Circle().trim(from: slice.start, to: slice.end)
                    .stroke(categoryColor(slice.categoryID), style: StrokeStyle(lineWidth: 18, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
                    .padding(9)
            }
            VStack(spacing: 3) {
                Text(LedgerMoney.text(total)).font(.subheadline.bold()).minimumScaleFactor(0.55)
                    .monospacedDigit().lineLimit(1)
                Text("so‘m").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 22)
        }.frame(width: 130, height: 130)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Kategoriyalar bo‘yicha xarajatlar")
            .accessibilityValue(categories.map { $0.category.name + ": " + LedgerMoney.text($0.amount) + " so‘m" }.joined(separator: ", "))
            .accessibilityIdentifier("hisob.expenseChart")
    }
    private func reportRow(_ title: String, _ value: Decimal, _ icon: String, color: Color = HisobStyle.ink, signed: Bool = false) -> some View {
        HStack {
            Label(title, systemImage: icon).foregroundStyle(color)
            Spacer()
            Text((signed ? LedgerMoney.signedText(value) : LedgerMoney.text(value)) + " so‘m").foregroundStyle(color).font(.headline).minimumScaleFactor(0.7).lineLimit(1)
        }
    }
}
