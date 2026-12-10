import SwiftUI

enum LedgerFilterContext { case history, report }

enum HistoryEntryType: String, CaseIterable {
    case all = "Barchasi", ordinary = "Oddiy", planned = "Rejalashtirilgan", loan = "Qarz"
}

struct HistoryOptions {
    var direction: LedgerKind?
    var type = HistoryEntryType.all
    var loanState: LedgerLoanState?

    @MainActor
    func categories(in store: LedgerStore) -> [LedgerCategory] {
        LedgerKind.allCases.filter { direction == nil || $0 == direction }
            .flatMap { store.categories($0, includeArchived: true) }
            .filter { (type == .all || !$0.isLoan) && (type != .planned || $0.kind == .expense) }
    }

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

private struct LedgerFilterActions: ToolbarContent {
    let clear: () -> Void
    let apply: () -> Void
    let dismiss: DismissAction
    var canApply = true

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            FormToolbarButton("Tozalash") { clear(); dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            FormToolbarButton("Qo‘llash") { apply(); dismiss() }.bold().disabled(!canApply)
        }
    }
}

private struct FilterDisclosure<Content: View>: View {
    let title: String
    let value: String
    let icon: String
    let identifier: String
    @Binding var isExpanded: Bool
    var showsExpandedValue = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: icon).frame(width: 22).foregroundStyle(HisobStyle.green)
                    Text(title).fontWeight(.medium)
                    Spacer(minLength: 4)
                    if !isExpanded || showsExpandedValue {
                        Text(value).foregroundStyle(HisobStyle.secondaryInk).multilineTextAlignment(.trailing)
                    }
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 14).padding(.vertical, 6)
                .frame(minHeight: 50).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title).accessibilityValue(value).accessibilityIdentifier(identifier)
            if isExpanded {
                Divider()
                content()
            }
        }
        .foregroundStyle(HisobStyle.ink)
        .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.card))
    }
}

private struct LedgerCategoryFilterPicker: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var selection: Set<String>
    @Binding var isExpanded: Bool
    let categories: [LedgerCategory]

    var body: some View {
        FilterDisclosure(title: "Kategoriya", value: store.categorySelectionLabel(selection),
                         icon: "tag", identifier: "hisob.chooseFilterCategory", isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                categoryOption("Barcha kategoriyalar", selected: selection.isEmpty) {
                    selection.removeAll()
                }.accessibilityIdentifier("hisob.filterCategory.all")
                ForEach([LedgerKind.income, .expense]) { kind in
                    let items = categories.filter { $0.kind == kind }
                    if !items.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(kind.title).font(.subheadline.weight(.semibold)).foregroundStyle(HisobStyle.secondaryInk)
                                .accessibilityAddTraits(.isHeader)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8),
                                                    count: textSize.isAccessibilitySize ? 1 : 2), spacing: 6) {
                                ForEach(items) { category in
                                    let tint = HisobStyle.categoryAccent(category, in: store.state.categories, scheme: colorScheme, fallback: HisobStyle.green)
                                    categoryOption(category.displayName, selected: selection.contains(category.id), tint: tint) {
                                        selection.formSymmetricDifference([category.id])
                                    }.accessibilityIdentifier("hisob.filterCategory." + category.id)
                                }
                            }
                        }
                    }
                }
            }.padding(12)
        }
    }

    private func categoryOption(_ name: String, selected: Bool, tint: Color = HisobStyle.green, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? tint : HisobStyle.secondaryInk).accessibilityHidden(true)
                Text(name).font(.subheadline).multilineTextAlignment(.leading)
            }.padding(.horizontal, 10).padding(.vertical, 4)
                .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight, alignment: .leading)
                .background(selected ? tint.opacity(0.12) : .clear,
                            in: RoundedRectangle(cornerRadius: AppRadius.control))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct LedgerFilterSheet: View {
    private enum Section { case period, direction, type, category, loan }
    private enum PeriodMode: String, CaseIterable {
        case all = "Barcha davrlar", months = "Oylik", dates = "Sana oralig‘i"
    }
    private enum DateField: String, Identifiable {
        var id: Self { self }
        case start = "Boshlanish", end = "Tugash"
    }

    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    let initial: LedgerFilter
    let context: LedgerFilterContext
    let clear: () -> Void
    let apply: (LedgerFilter, HistoryOptions) -> Void

    @State private var options: HistoryOptions
    @State private var categories: Set<String>
    @State private var expanded: Section?
    @State private var mode: PeriodMode
    @State private var choosingMode = true
    @State private var chosenMonths: Set<String>?
    @State private var monthListYear: Int
    @State private var rangeStart: Date?
    @State private var rangeEnd: Date?
    @State private var dateField: DateField?
    @State private var contentHeight: CGFloat = 260

    init(initial: LedgerFilter, context: LedgerFilterContext, options: HistoryOptions = .init(),
         clear: @escaping () -> Void,
         apply: @escaping (LedgerFilter, HistoryOptions) -> Void) {
        self.initial = initial
        self.context = context
        self.clear = clear
        self.apply = apply
        _categories = State(initialValue: initial.categoryIDs)
        _options = State(initialValue: options)
        let mode: PeriodMode = initial.period == .all ? .all : initial.period == .month ? .months : .dates
        _mode = State(initialValue: mode)
        _monthListYear = State(initialValue: LedgerMonth(initial.start).year)
        if mode == .dates {
            _rangeStart = State(initialValue: initial.days.lowerBound)
            _rangeEnd = State(initialValue: initial.days.upperBound)
        }
    }

    var body: some View {
        NavigationStack() {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                    periodDisclosure
                    if context == .history { historyFields }
                    if context == .report || options.type != .loan {
                        LedgerCategoryFilterPicker(selection: $categories, isExpanded: disclosure(.category),
                                                   categories: context == .history ? options.categories(in: store) : store.state.categories)
                    }
                }.padding(AppSpacing.pageInset)
                    .onGeometryChange(for: CGFloat.self) { ceil($0.size.height) } action: { contentHeight = $0 }
            }
            .background(HisobStyle.surface)
            .formHeader("Filtrlar")
            .toolbar {
                LedgerFilterActions(clear: clear, apply: {
                    if let result { apply(result, options) }
                }, dismiss: dismiss, canApply: result != nil)
            }
            .sheet(item: $dateField) { field in
                let minimum = field == .end ? rangeStart : nil
                let date = field == .start ? rangeStart ?? rangeEnd : rangeEnd ?? rangeStart
                AppDayPicker(title: field.rawValue, date: date ?? Date(), calendar: LedgerDate.calendar, minimum: minimum, surface: HisobStyle.surface) { day in
                    selectDate(day, for: field)
                }
            }
        }
        .tint(HisobStyle.green)
        .presentationDragIndicator(.visible)
        .presentationDetents(detents)
    }

    private var detents: Set<PresentationDetent> {
        if textSize.isAccessibilitySize { return [.large] }
        if expanded == .period && !choosingMode && mode == .months &&
            (!usesSalaryMonths || store.payCycles.count > 6) { return [.large] }
        return [.height(contentHeight + 66), .large]
    }

    private func disclosure(_ section: Section) -> Binding<Bool> {
        Binding(get: { expanded == section }, set: { open in
            expanded = open ? section : nil
            if section == .period && open { choosingMode = true }
        })
    }

    private var periodDisclosure: some View {
        FilterDisclosure(title: "Davr", value: periodValue, icon: "calendar", identifier: "hisob.choosePeriod",
                         isExpanded: disclosure(.period), showsExpandedValue: true) {
            if choosingMode {
                ForEach(PeriodMode.allCases, id: \.self) { choice in
                    selectionRow(choice.rawValue, selected: mode == choice) {
                        if choice == .months && mode != .months { chosenMonths = [] }
                        mode = choice
                        choosingMode = false
                        if choice == .all { expanded = nil }
                    }
                    if choice != PeriodMode.allCases.last { Divider() }
                }
            } else if mode == .months {
                monthList
            } else if mode == .dates {
                dateRow(.start, day: rangeStart)
                Divider()
                dateRow(.end, day: rangeEnd)
            }
        }
    }

    private var periodValue: String {
        if mode == .dates && (rangeStart == nil || rangeEnd == nil) { return mode.rawValue }
        guard let result else { return mode.rawValue }
        if let cycle = store.cycle(for: result.paySelection) { return cycle.displayTitle }
        if result.paySelection == .current { return "Oylik" }
        return result.reportPeriodTitle
    }

    private var usesSalaryMonths: Bool { store.periodMode == .salary || initial.paySelection != nil }

    private var selectedMonths: Set<String> {
        if let chosenMonths { return chosenMonths }
        guard initial.period == .month else { return [] }
        if let ids = initial.paySelection?.multipleMonths { return ids }
        if let cycle = store.cycle(for: initial.paySelection) { return [cycle.id] }
        if usesSalaryMonths { return [] }
        return initial.calendarMonthIDs.isEmpty ? [LedgerMonth(initial.start).key] : initial.calendarMonthIDs
    }

    private var result: LedgerFilter? {
        switch mode {
        case .all:
            return LedgerFilter(period: .all, categoryIDs: categories)
        case .dates:
            guard let rangeStart, let rangeEnd, rangeStart <= rangeEnd else { return nil }
            return LedgerFilter(period: .range, start: rangeStart, end: rangeEnd, categoryIDs: categories)
        case .months:
            if chosenMonths == nil && initial.period == .month {
                var original = initial
                original.categoryIDs = categories
                return original
            }
            let months = selectedMonths
            guard let latest = months.max(), let start = LedgerDate.date(latest + "-01") else { return nil }
            var filter = LedgerFilter(start: start, categoryIDs: categories)
            if usesSalaryMonths {
                if months.count > 1 { filter.paySelection = .months(months) }
                else { filter.paySelection = store.cycle(for: .current)?.id == latest ? .current : .month(latest) }
            } else if months.count > 1 {
                filter.calendarMonthIDs = months
            }
            return filter
        }
    }

    @ViewBuilder private var monthList: some View {
        if usesSalaryMonths {
            if store.payCycles.isEmpty {
                Text("Birinchi oylik tushumini kiriting").foregroundStyle(HisobStyle.secondaryInk).padding(14)
            }
            ForEach(store.payCycles.reversed()) { cycle in
                monthRow(id: cycle.id, title: cycle.displayTitle, caption: cycle.dateCaption)
                    .accessibilityIdentifier("hisob.salaryPeriod." + cycle.id)
            }
        } else {
            HStack {
                Button { monthListYear -= 1 } label: { Image(systemName: "chevron.left").appIconTarget() }
                    .disabled(monthListYear <= 1900).accessibilityLabel("Oldingi yil")
                Spacer()
                Text(String(monthListYear)).font(.headline)
                Spacer()
                Button { monthListYear += 1 } label: { Image(systemName: "chevron.right").appIconTarget() }
                    .disabled(monthListYear >= 9999).accessibilityLabel("Keyingi yil")
            }.padding(.horizontal, 8)
            ForEach(1...12, id: \.self) { number in
                let month = LedgerMonth(year: monthListYear, month: number)
                monthRow(id: month.key, title: month.title, caption: nil)
                    .accessibilityIdentifier("hisob.calendarMonth." + month.key)
            }
        }
    }

    private func monthRow(id: String, title: String, caption: String?) -> some View {
        selectionRow(title, caption: caption, selected: selectedMonths.contains(id)) {
            if context == .report { chosenMonths = selectedMonths.symmetricDifference([id]) }
            else {
                chosenMonths = [id]
                expanded = nil
            }
        }
    }

    private func dateRow(_ field: DateField, day: Date?) -> some View {
        let value = day.map { LedgerDate.shortLabel(LedgerDate.key($0), includeYear: true) } ?? "Tanlash"
        return Button { dateField = field } label: {
            HStack {
                Text(field.rawValue)
                Spacer()
                Text(value).foregroundStyle(HisobStyle.secondaryInk)
            }.padding(.horizontal, 18).frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(field.rawValue).accessibilityValue(value)
    }

    private func selectDate(_ day: Date, for field: DateField) {
        let day = LedgerDate.calendar.startOfDay(for: day)
        if field == .start {
            rangeStart = day
            if let end = rangeEnd, end < day { rangeEnd = nil }
        } else {
            rangeEnd = day
        }
        if rangeStart != nil && rangeEnd != nil { expanded = nil }
    }

    @ViewBuilder private var historyFields: some View {
        choiceSection(.direction, title: "Yo‘nalish", icon: "arrow.left.arrow.right", id: "hisob.direction",
                      choices: [nil, .income, .expense], selected: options.direction,
                      label: { $0?.title ?? "Barchasi" }) { kind in
            options.direction = kind
            if kind == .income && options.type == .planned { options.type = .all }
            reconcileCategories()
        }
        choiceSection(.type, title: "Yozuv turi", icon: "list.bullet.rectangle", id: "hisob.entryType",
                      choices: HistoryEntryType.allCases, selected: options.type, label: { $0.rawValue }) { type in
            options.type = type
            if type != .loan { options.loanState = nil }
            if type == .planned && options.direction == .income { options.direction = .expense }
            reconcileCategories()
        }
        if options.type == .loan {
            choiceSection(.loan, title: "Qarz holati", icon: "arrow.left.arrow.right", id: "hisob.historyLoanState",
                          choices: [nil] + LedgerLoanState.allCases.map(Optional.some), selected: options.loanState,
                          label: { $0?.rawValue ?? "Barchasi" }) { options.loanState = $0 }
        }
    }

    private func reconcileCategories() {
        if options.type == .loan {
            categories.removeAll()
        } else {
            categories.formIntersection(options.categories(in: store).map(\.id))
        }
    }

    private func choiceSection<Value: Hashable>(_ section: Section, title: String, icon: String, id: String,
                                                choices: [Value], selected: Value, label: @escaping (Value) -> String,
                                                choose: @escaping (Value) -> Void) -> some View {
        FilterDisclosure(title: title, value: label(selected), icon: icon, identifier: id, isExpanded: disclosure(section)) {
            ForEach(choices, id: \.self) { choice in
                selectionRow(label(choice), selected: selected == choice) {
                    choose(choice)
                    expanded = nil
                }
                if choice != choices.last { Divider().padding(.leading, 18) }
            }
        }
    }

    private func selectionRow(_ title: String, caption: String? = nil, selected: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                    if let caption { Text(caption).font(.footnote).foregroundStyle(HisobStyle.secondaryInk) }
                }
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(HisobStyle.green).accessibilityHidden(true) }
            }
            .padding(.horizontal, 18).padding(.vertical, 7)
            .frame(minHeight: AppControl.minimumHeight)
            .background(selected ? HisobStyle.green.opacity(0.1) : .clear)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
