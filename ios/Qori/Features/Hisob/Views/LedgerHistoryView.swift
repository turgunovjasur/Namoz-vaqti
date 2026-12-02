import SwiftUI

struct LedgerHistoryView: View {
    @EnvironmentObject private var store: LedgerStore
    @Binding var filter: LedgerFilter
    var showsOpenLoans = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedKinds: Set<LedgerKind> = [.income, .expense]
    @State private var query = ""
    @State private var isSearching = false
    @State private var focusSearchOnOpen = false
    @State private var editor: LedgerEditorRoute?

    var body: some View {
        let kind = selectedKinds.count == 1 ? selectedKinds.first : nil
        let results = showsOpenLoans ? store.openLoanEntries(filter: filter, kind: kind, query: query)
            : store.historyEntries(filter: filter, kind: kind, query: query)
        let totals = LedgerTotals(results)
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                LedgerPeriodSelector(filter: $filter, loanDates: showsOpenLoans)
                let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                layout {
                    ForEach(showsOpenLoans ? [LedgerKind.expense, .income] : [.income, .expense]) { kind in
                        let title = showsOpenLoans ? (kind == .expense ? "Menga qaytariladi" : "Men qaytaraman") : kind.title
                        let total = showsOpenLoans
                            ? results.filter { $0.kind == kind }.reduce(Decimal.zero) { $0 + Decimal(store.remaining($1)) }
                            : (kind == .income ? totals.income : totals.expense)
                        LedgerKindButton(kind: kind, title: title, amount: total, selectedKinds: $selectedKinds)
                    }
                }
                if !showsOpenLoans { LedgerOpenLoansLink(count: store.openLoans.count) }
                Text("\(results.count) ta " + (showsOpenLoans ? "qarz" : "yozuv") + " · so‘m")
                    .font(.subheadline).foregroundStyle(.secondary)
                if results.isEmpty {
                    if showsOpenLoans {
                        LedgerEmptyView(title: "Ochiq qarz yo‘q", message: store.openLoans.isEmpty
                                        ? "Qaytarilishi kerak bo‘lgan qarzlar shu yerda ko‘rinadi."
                                        : "Davr, qarz turi yoki qidiruvni o‘zgartiring.")
                        if !query.isEmpty { Button("Qidiruvni tozalash") { query = "" } }
                    } else if query.isEmpty {
                        LedgerEmptyView(title: "Yozuv topilmadi", message: "Boshqa davr, kategoriya yoki yozuv turini tanlang.")
                    } else {
                        LedgerEmptyView(title: "Yozuv topilmadi", message: "Boshqa izoh yoki kategoriya nomini qidiring.")
                        Button("Qidiruvni tozalash") { query = "" }
                    }
                } else {
                    LedgerEntryGroups(entries: results, showsOpenLoans: showsOpenLoans) { entry in
                        InputKeyboard.dismiss()
                        editor = .init(entry: entry)
                    }
                }
            }.padding(AppSpacing.pageInset)
        }.scrollDismissesKeyboard(.interactively).background(Palette.paper)
            .menuHeader(showsOpenLoans ? "Ochiq qarzlar" : "Yozuvlar tarixi", showsTitle: !isSearching)
            .toolbar(.visible, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .navigationBarBackButtonHidden(isSearching)
            .toolbar {
                if isSearching {
                    ToolbarItem(placement: .principal) {
                        HistorySearchField(query: $query, focusOnOpen: $focusSearchOnOpen, placeholder: showsOpenLoans ? "Ism yoki izoh" : "Izoh yoki kategoriya")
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
            .sheet(item: $editor) { LedgerEntrySheet(entry: $0.entry) }
            .safeAreaInset(edge: .bottom) { LedgerUndoBar().padding(.horizontal, AppSpacing.pageInset) }
            .tint(HisobStyle.green)
    }

}

private struct LedgerKindButton: View {
    let kind: LedgerKind
    let title: String
    let amount: Decimal
    @Binding var selectedKinds: Set<LedgerKind>

    var body: some View {
        let selected = selectedKinds.contains(kind)
        return VStack(spacing: 6) {
            Button {
                InputKeyboard.dismiss()
                if selected {
                    if selectedKinds.count > 1 { selectedKinds.remove(kind) }
                } else { selectedKinds.insert(kind) }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .accessibilityHidden(true)
                    Text(title)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(selected ? .white : HisobStyle.ink)
                .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                .background(selected ? HisobStyle.buttonGreen : Color(uiColor: .systemGray6),
                            in: RoundedRectangle(cornerRadius: AppRadius.control))
                .overlay(RoundedRectangle(cornerRadius: AppRadius.control).strokeBorder(.secondary.opacity(0.2)))
            }
            .buttonStyle(.plain)
            .accessibilityValue(selected ? "Yoqilgan" : "O‘chiq")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("hisob.kind." + kind.rawValue)
            if selected {
                Text(LedgerMoney.text(amount) + " so‘m")
                    .font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                    .accessibilityIdentifier("hisob.total." + kind.rawValue)
            }
        }.frame(maxWidth: .infinity)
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

private struct LedgerOpenLoansLink: View {
    let count: Int

    var body: some View {
        NavigationLink {
            LedgerOpenLoansView()
        } label: {
            HStack(spacing: 10) {
                Label("Ochiq qarzlar", systemImage: "arrow.left.arrow.right").font(.headline)
                Spacer()
                Text(String(count)).font(.subheadline.monospacedDigit())
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }.padding(.horizontal, 16).frame(minHeight: AppControl.minimumHeight)
                .foregroundStyle(HisobStyle.green)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        }.buttonStyle(.plain)
            .accessibilityLabel("Ochiq qarzlar").accessibilityValue("\(count) ta")
            .accessibilityHint("Barcha davrlardagi qarz qoldiqlarini ochadi")
            .accessibilityIdentifier("hisob.openLoans")
    }
}

private struct LedgerOpenLoansView: View {
    @State private var filter = LedgerFilter(period: .all)

    var body: some View {
        LedgerHistoryView(filter: $filter, showsOpenLoans: true)
            .onAppear { InputKeyboard.dismiss() }
    }
}

struct LedgerReportView: View {
    @EnvironmentObject private var store: LedgerStore
    @Binding var filter: LedgerFilter
    var body: some View {
        let entries = store.entries(filter: filter, newestFirst: false)
        let total = LedgerTotals(entries)
        let categories = store.expenseCategories(entries: entries)
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                LedgerPeriodSelector(filter: $filter)
                VStack(spacing: 12) {
                    reportRow("Kirim", total.income, "arrow.down.left", color: HisobStyle.green)
                    Divider()
                    reportRow("Chiqim", total.expense, "arrow.up.right", color: HisobStyle.red)
                    Divider()
                    reportRow("Qarz", total.loanDifference, "arrow.left.arrow.right", color: HisobStyle.loanColor(total.loanDifference), signed: true)
                    Divider()
                    reportRow(filter.period.differenceTitle, total.difference, "equal")
                }.padding(18).background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.card))
                Text("Xarajatlar tarkibi").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                if categories.isEmpty {
                    LedgerEmptyView(title: "Bu tanlovda xarajat yo‘q", message: "Chiqim qo‘shilgach, kategoriya hisoboti shu yerda ko‘rinadi.")
                } else {
                    expenseChart(categories, total: total.expense)
                    VStack(spacing: 0) {
                        ForEach(categories) { item in
                            if item.id != categories.first?.id { Divider() }
                            categoryRow(item, total: total.expense)
                        }
                    }.padding(.horizontal, 16).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                }
            }.padding(AppSpacing.pageInset)
        }.background(Palette.paper).menuHeader(filter.period.reportTitle)
            .toolbar(.visible, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .tint(HisobStyle.green)
    }
    private func categoryRow(_ item: LedgerCategoryTotal, total: Decimal) -> some View {
        let fraction = NSDecimalNumber(decimal: item.amount / total).doubleValue
        let percent = fraction < 0.01 ? "<1%" : "\(Int((fraction * 100).rounded()))%"
        return VStack(spacing: 6) {
            HStack {
                Circle().fill(categoryColor(item.id)).frame(width: 10, height: 10).accessibilityHidden(true)
                Text(item.category.displayName)
                Spacer(minLength: 10)
                Text(LedgerMoney.text(item.amount) + " so‘m").font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            HStack {
                ProgressView(value: fraction).tint(categoryColor(item.id)).accessibilityHidden(true)
                Text(percent).font(.caption).foregroundStyle(.secondary).frame(minWidth: 38, alignment: .trailing)
            }
        }.padding(.vertical, 12).accessibilityElement(children: .combine)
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
                    .stroke(categoryColor(slice.categoryID), style: StrokeStyle(lineWidth: 28, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
                    .padding(14)
            }
            VStack(spacing: 7) {
                Text("Jami chiqim").font(.caption).foregroundStyle(.secondary)
                Text(LedgerMoney.compact(total).label)
                    .font(.title3.bold()).minimumScaleFactor(0.7).lineLimit(1)
                Text(LedgerMoney.text(total) + " so‘m")
                    .font(.footnote).monospacedDigit().foregroundStyle(HisobStyle.ink).minimumScaleFactor(0.75).lineLimit(1)
            }.frame(width: 150)
        }.frame(width: 220, height: 220).frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Xarajatlar tarkibi diagrammasi")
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
