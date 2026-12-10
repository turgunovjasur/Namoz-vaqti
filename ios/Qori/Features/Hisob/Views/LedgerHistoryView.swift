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
                Section {
                    ForEach(groups[day] ?? []) { entry in
                        Button {
                            InputKeyboard.dismiss()
                            editor = .init(entry: entry)
                        } label: { LedgerEntryRow(entry: entry) }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                        .listRowBackground(HisobStyle.card)
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 12) {
                        if day == days.first { summary(totals, results: results) }
                        Text(LedgerEntryGroups.heading(for: day))
                            .font(.subheadline.weight(.semibold)).textCase(nil)
                            .foregroundStyle(HisobStyle.secondaryInk).accessibilityAddTraits(.isHeader)
                            .padding(.leading, 12)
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
                let amount = LedgerMoney.text(LedgerTotals(results).planned) + " so‘m"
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

struct LedgerReportView: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.colorScheme) private var colorScheme
    let filter: LedgerFilter
    @State private var direction = LedgerKind.expense
    @State private var selectedID: String?
    @State private var editor: LedgerEditorRoute?

    private var periodTitle: String {
        if let cycle = store.cycle(for: filter.paySelection) { return cycle.title }
        return filter.paySelection == nil ? filter.reportPeriodTitle : "Oylik davri"
    }

    var body: some View {
        let entries = store.entries(filter: filter)
        let totals = LedgerTotals(entries)
        let categories = store.categoryTotals(for: direction, entries: entries)
        let selected = categories.first { $0.id == selectedID } ?? categories.first
        let colors = categoryColors()
        let sectionTitle = direction == .expense ? "Xarajatlar tarkibi" : "Kirimlar tarkibi"

        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.sectionGap) {
                overviewCard(totals)
                if let selected {
                    breakdownCard(title: sectionTitle, categories: categories, selectedID: selected.id,
                                  total: direction == .expense ? totals.expense : totals.income, colors: colors)
                    let rows = entries.filter { $0.categoryID == selected.id && !$0.isPlanned && !$0.isLoan }
                    entriesCard(selected, rows: rows, tint: colors[selected.id] ?? HisobStyle.green)
                } else {
                    LedgerEmptyView(title: sectionTitle, message: direction == .expense
                                    ? "Bu davrda to‘langan chiqim yo‘q." : "Bu davrda kirim yo‘q.")
                }
            }.padding(AppSpacing.pageInset)
        }
        .foregroundStyle(HisobStyle.ink).background(HisobStyle.surface)
        .menuHeader(filter.reportTitle)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                ShareLink(item: reportText(totals, categories: categories, title: sectionTitle)) {
                    Image(systemName: "square.and.arrow.up")
                }.accessibilityLabel("Hisobotni ulashish")
            }
        }
        .sheet(item: $editor) { LedgerEntrySheet(entry: $0.entry) }
        .toolbar(.visible, for: .navigationBar).toolbar(.hidden, for: .tabBar)
        .tint(HisobStyle.green)
    }

    private func overviewCard(_ totals: LedgerTotals) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Label {
                    Text(periodTitle).accessibilityIdentifier("hisob.reportPeriod")
                } icon: {
                    Image(systemName: "calendar")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.bottom, 4)
                Text(filter.differenceTitle).font(.subheadline).foregroundStyle(HisobStyle.secondaryInk)
                Text(LedgerMoney.signedText(totals.difference) + " so‘m")
                    .font(.largeTitle.bold()).monospacedDigit()
                    .foregroundStyle(totals.difference < 0 ? HisobStyle.red : HisobStyle.green)
                    .minimumScaleFactor(0.65).lineLimit(1)
                Divider().padding(.vertical, 4)
                reportRow {
                    Text("Qarzlar farqi")
                } amount: {
                    Text(LedgerMoney.signedText(totals.loanDifference) + " so‘m").monospacedDigit()
                }
                .font(.subheadline).foregroundStyle(HisobStyle.secondaryInk)
            }
            .padding(AppSpacing.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HisobStyle.mint)

            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
            layout {
                directionButton(.income, amount: totals.income)
                directionButton(.expense, amount: totals.expense)
            }
        }
        .background(HisobStyle.card)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private func breakdownCard(title: String, categories: [LedgerCategoryTotal], selectedID: String,
                               total: Decimal, colors: [String: Color]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            GeometryReader { proxy in
                HStack(spacing: 0) {
                    ForEach(LedgerExpenseSlice.make(categories)) { slice in
                        Rectangle().fill(colors[slice.id] ?? HisobStyle.green)
                            .frame(width: proxy.size.width * (slice.end - slice.start))
                    }
                }
            }
            .frame(height: 12).clipShape(Capsule())
            .accessibilityHidden(true)

            let columns = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading),
                                count: textSize >= .xxLarge ? 1 : 2)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
                ForEach(categories) { category in
                    categoryButton(category, selected: category.id == selectedID, total: total,
                                   color: colors[category.id] ?? HisobStyle.green)
                }
            }
        }
        .padding(AppSpacing.pageInset)
        .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private func entriesCard(_ selected: LedgerCategoryTotal, rows: [LedgerEntry], tint: Color) -> some View {
        let groups = Dictionary(grouping: rows, by: \.day)
        return LazyVStack(alignment: .leading, spacing: 0) {
            reportRow {
                HStack(spacing: 8) {
                    categoryIcon(selected.category.symbol, color: tint)
                    Text(selected.category.displayName + " yozuvlari")
                        .font(.headline).accessibilityAddTraits(.isHeader)
                }
            } amount: {
                Text(LedgerMoney.text(selected.amount) + " so‘m")
                    .font(.headline).monospacedDigit()
                    .accessibilityIdentifier("hisob.reportCategoryAmount")
            }
            .padding(.bottom, 12)
            Divider()
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                let dayEntries = groups[day] ?? []
                Text(LedgerDate.label(day, includeYear: !day.hasPrefix(String(LedgerMonth(filter.start).year))))
                    .font(.footnote.weight(.semibold)).foregroundStyle(HisobStyle.secondaryInk)
                    .padding(.top, 12).accessibilityAddTraits(.isHeader)
                ForEach(dayEntries) { entry in
                    if entry.id != dayEntries.first?.id { Divider() }
                    Button {
                        editor = .init(entry: entry)
                    } label: {
                        reportRow {
                            Text(entry.note.isEmpty ? selected.category.displayName : entry.note)
                        } amount: {
                            HStack(spacing: 6) {
                                Text((direction == .income ? "+" : "−") + LedgerMoney.text(Decimal(entry.amount)) + " so‘m")
                                    .fontWeight(.medium).monospacedDigit()
                                Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                                    .foregroundStyle(HisobStyle.secondaryInk).accessibilityHidden(true)
                            }
                        }
                        .font(.subheadline).frame(minHeight: AppControl.minimumHeight)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
        .padding(AppSpacing.pageInset)
        .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private func reportRow<Title: View, Amount: View>(@ViewBuilder title: () -> Title,
                                                      @ViewBuilder amount: () -> Amount) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                title().fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                amount().fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 4) {
                title()
                amount()
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func directionButton(_ kind: LedgerKind, amount: Decimal) -> some View {
        let color = kind == .income ? HisobStyle.green : HisobStyle.weekend
        return Button {
            if direction != kind {
                selectedID = nil
                direction = kind
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Label(kind.title, systemImage: kind == .income ? "arrow.down.left" : "arrow.up.right")
                    .font(.subheadline)
                Text(LedgerMoney.text(amount) + " so‘m").font(.headline)
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
            }
            .foregroundStyle(color)
            .padding(.horizontal, 12).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(kind == direction ? color.opacity(0.07) : .clear)
            .overlay(alignment: .bottom) { if kind == direction { Rectangle().fill(color).frame(height: 3) } }
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(kind.title).accessibilityValue(LedgerMoney.text(amount) + " so‘m")
            .accessibilityAddTraits(kind == direction ? .isSelected : [])
            .accessibilityIdentifier("hisob.reportDirection." + kind.rawValue)
    }

    private func categoryButton(_ item: LedgerCategoryTotal, selected: Bool, total: Decimal, color: Color) -> some View {
        let fraction = total > 0 ? NSDecimalNumber(decimal: item.amount / total).doubleValue : 0
        let percent = fraction < 0.01 ? "<1%" : "\(Int((fraction * 100).rounded()))%"
        return Button {
            selectedID = item.id
        } label: {
            HStack(spacing: 6) {
                if selected {
                    Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(color)
                } else {
                    Circle().fill(color).frame(width: 9, height: 9)
                }
                Text(item.category.displayName)
                Spacer(minLength: 0)
                Text(percent).foregroundStyle(HisobStyle.secondaryInk).monospacedDigit().fixedSize()
            }
            .font(.subheadline)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? color.opacity(0.10) : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .overlay { if selected { RoundedRectangle(cornerRadius: 8).strokeBorder(color, lineWidth: 1.5) } }
            .frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(item.category.displayName).accessibilityValue(percent)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("hisob.reportCategory." + item.id)
    }

    private func categoryIcon(_ symbol: String, color: Color) -> some View {
        Image(systemName: symbol).font(.body.weight(.medium))
            .frame(width: 34, height: 34).foregroundStyle(color)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }

    private func categoryColors() -> [String: Color] {
        let categories = store.categories(direction, includeArchived: true).filter { !$0.isLoan }
        return Dictionary(uniqueKeysWithValues: categories.enumerated().map { index, category in
            (category.id, HisobStyle.categoryColor(at: index, scheme: colorScheme))
        })
    }

    private func reportText(_ total: LedgerTotals, categories: [LedgerCategoryTotal], title: String) -> String {
        var lines = [periodTitle]
        for (label, amount) in [("Kirim", total.income), ("Chiqim", total.expense),
                                ("Qarzlar farqi", total.loanDifference), (filter.differenceTitle, total.difference)] {
            lines.append(label + "  " + LedgerMoney.text(amount) + " so‘m")
        }
        if !categories.isEmpty {
            lines.append(title)
            lines += categories.map { $0.category.displayName + "  " + LedgerMoney.text($0.amount) + " so‘m" }
        }
        return lines.joined(separator: "\n")
    }
}
