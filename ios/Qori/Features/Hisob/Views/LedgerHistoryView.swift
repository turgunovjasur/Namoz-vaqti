import SwiftUI

struct LedgerHistoryView: View {
    @EnvironmentObject private var store: LedgerStore
    @State private var filter: LedgerFilter
    @State private var options = HistoryOptions()
    @State private var showingFilters = false
    @State private var query = ""
    @State private var isSearching = false
    @State private var focusSearchOnOpen = false
    @ScaledMetric(relativeTo: .body) private var searchLineHeight: CGFloat = 28
    @State private var editor: LedgerEditorRoute?

    init(initial: LedgerFilter, plannedOnly: Bool = false) {
        _filter = State(initialValue: initial)
        _options = State(initialValue: HistoryOptions(type: plannedOnly ? .planned : .all))
    }

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = options.entries(in: store, period: filter, query: term)
        let totals = LedgerTotals(term.isEmpty && options.type != .planned
                                  ? store.historyEntries(filter: periodOnly, newestFirst: false)
                                  : results)
        let groups = Dictionary(grouping: results, by: \.day)
        let days = groups.keys.sorted(by: >)
        List {
            if results.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        if term.isEmpty {
                            LedgerEmptyView(title: "Yozuv topilmadi", message: "Boshqa davr, kategoriya yoki yozuv turini tanlang.")
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("hisob.historyEmpty")
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: "magnifyingglass").font(.largeTitle)
                                    .foregroundStyle(HisobStyle.green).padding(15)
                                    .background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: 16))
                                    .accessibilityHidden(true)
                                Text("Yozuv topilmadi").font(.title3.bold())
                                Text("Boshqa izoh yoki kategoriya nomini qidiring.").foregroundStyle(HisobStyle.secondaryInk)
                                Button("Qidiruvni tozalash") { query = "" }.buttonStyle(.bordered)
                            }.multilineTextAlignment(.center).padding(.vertical, 32).frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.top, AppSpacing.cardGap)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } header: {
                    summary(totals, results: results)
                        .listRowInsets(EdgeInsets())
                }
            }
            ForEach(days, id: \.self) { day in
                let rows = groups[day] ?? []
                Section {
                    ForEach(rows) { entry in
                        Button {
                            InputKeyboard.dismiss()
                            editor = .init(entry: entry)
                        } label: { LedgerEntryRow(entry: entry) }
                        .buttonStyle(.plain)
                        .listRowSeparator(entry.id == rows.last?.id ? .hidden : .automatic, edges: .bottom)
                        .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                        .listRowBackground(HisobStyle.card)
                    }
                    if let total = LedgerDayTotal(entries: rows) {
                        VStack(spacing: 0) {
                            Rectangle().fill(Color(uiColor: .separator)).frame(height: 1)
                            total
                        }
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                        .listRowBackground(HisobStyle.card)
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 12) {
                        if day == days.first { summary(totals, results: results) }
                        LedgerDayHeader(day: day)
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 6, trailing: 0))
                }
            }
        }.listStyle(.insetGrouped).groupedPageSpacing()
            .scrollContentBackground(.hidden).background(HisobStyle.surface)
            .scrollDismissesKeyboard(.interactively)
            .menuHeader("Yozuvlar tarixi")
            .toolbar(isSearching ? .hidden : .visible, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                if isSearching { searchBar }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showingFilters = true } label: {
                        Image(systemName: activeLabel.isEmpty ? "slider.horizontal.3" : "line.3.horizontal.decrease.circle.fill")
                    }.accessibilityLabel("Filtrlar").accessibilityIdentifier("hisob.historyFilters")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        focusSearchOnOpen = true
                        isSearching = true
                    } label: {
                        Label("Qidirish", systemImage: "magnifyingglass")
                    }.accessibilityIdentifier("hisob.search")
                }
            }
            .sheet(isPresented: $showingFilters) {
                LedgerFilterSheet(initial: filter, context: .history, options: options, clear: clearFilters) { period, newOptions in
                    filter = period
                    options = newOptions
                }
            }
            .sheet(item: $editor) { LedgerEntrySheet(entry: $0.entry) }
            .safeAreaInset(edge: .bottom) { LedgerUndoBar().padding(.horizontal, AppSpacing.pageInset) }
            .tint(HisobStyle.green)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(HisobStyle.secondaryInk).accessibilityHidden(true)
                HistorySearchField(query: $query, focusOnOpen: $focusSearchOnOpen, placeholder: "Izoh yoki kategoriya")
                    .frame(maxWidth: .infinity)
                    .frame(height: max(AppControl.minimumHeight, searchLineHeight))
            }
            .padding(.horizontal, 12)
            .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.control))
            Button {
                InputKeyboard.dismiss()
                query = ""
                isSearching = false
            } label: {
                Image(systemName: "xmark").appIconTarget()
                    .background(HisobStyle.card, in: Circle())
            }.accessibilityLabel("Bekor qilish")
        }
        .padding(.horizontal, AppSpacing.pageInset).padding(.vertical, 6)
        .background(HisobStyle.surface)
    }

    private func summary(_ totals: LedgerTotals, results: [LedgerEntry]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if options.type != .planned {
                Text("\(results.count) ta yozuv")
                    .font(.caption.weight(.medium)).foregroundStyle(HisobStyle.secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 12)
                VStack(alignment: .leading, spacing: 8) {
                    total(.income, totals.income)
                    Divider()
                    total(.expense, totals.expense)
                }.padding(12).background(HisobStyle.summaryCard, in: RoundedRectangle(cornerRadius: AppRadius.card))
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
                let amount = LedgerMoney.text(totals.planned) + " so‘m"
                LabeledContent("\(results.count) ta reja", value: amount)
                    .foregroundStyle(HisobStyle.ink).font(.headline).monospacedDigit().padding(12)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(results.count) ta reja").accessibilityValue(amount)
                    .accessibilityIdentifier("hisob.plannedTotal")
                    .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
            }
        }
        .font(.body).foregroundStyle(HisobStyle.ink).textCase(nil).buttonStyle(.borderless)
        .accessibilityRemoveTraits(.isHeader)
    }

    private var periodOnly: LedgerFilter {
        var period = filter
        period.categoryIDs.removeAll()
        return period
    }

    private var activeLabel: String {
        var parts: [String] = []
        let defaultPeriod = store.defaultFilter
        if filter.period != defaultPeriod.period || filter.paySelection != defaultPeriod.paySelection ||
            (filter.paySelection == nil && LedgerMonth(filter.start) != LedgerMonth(defaultPeriod.start)) {
            parts.append(store.cycle(for: filter.paySelection)?.displayTitle ?? filter.reportPeriodTitle)
        }
        if let direction = options.direction { parts.append(direction.title) }
        if options.type == .loan, let state = options.loanState {
            parts.append(state.rawValue + " qarzlar")
        } else if options.type != .all { parts.append(options.type.rawValue) }
        if !filter.categoryIDs.isEmpty { parts.append(store.categorySelectionLabel(filter.categoryIDs)) }
        return parts.joined(separator: " · ")
    }

    private func clearFilters() {
        filter = store.defaultFilter
        options = HistoryOptions()
    }

    private func total(_ kind: LedgerKind, _ amount: Decimal) -> some View {
        HStack(spacing: 5) {
            Image(systemName: kind == .income ? "arrow.down.circle" : "arrow.up.circle").foregroundStyle(kind == .income ? HisobStyle.green : HisobStyle.expense)
            Text(kind.title).foregroundStyle(HisobStyle.secondaryInk)
                .accessibilityIdentifier("hisob.totalTitle." + kind.rawValue)
            Spacer()
            let sign = amount == 0 ? "" : (kind == .income ? "+" : "−")
            Text(sign + LedgerMoney.text(amount) + " so‘m")
                .fontWeight(.semibold).monospacedDigit()
                .foregroundStyle(kind == .income ? HisobStyle.green : HisobStyle.expense)
                .accessibilityLabel(LedgerMoney.text(amount) + " so‘m")
                .accessibilityIdentifier("hisob.total." + kind.rawValue)
        }.font(.subheadline)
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
        field.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: UIColor(HisobStyle.secondaryInk)])
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = UIColor(HisobStyle.ink)
        field.accessibilityLabel = "Izoh yoki kategoriya bo‘yicha qidirish"
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.accessibilityIdentifier = "hisob.searchField"
        field.borderStyle = .none
        field.backgroundColor = .clear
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
