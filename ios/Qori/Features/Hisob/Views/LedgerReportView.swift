import SwiftUI

struct LedgerReportView: View {
    // The donut, legend and change list all use the same category IDs.
    private enum ScrollTarget: Hashable { case category(String) }
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.colorScheme) private var colorScheme
    @State private var filter: LedgerFilter
    @State private var direction = LedgerKind.expense
    @State private var selectedID: String?
    @State private var editor: LedgerEditorRoute?
    @State private var showingFilters = false
    @State private var expanded = false

    init(filter: LedgerFilter) { _filter = State(initialValue: filter) }

    private var periodTitle: String {
        if let cycle = store.cycle(for: filter.paySelection) { return cycle.title }
        return filter.paySelection == nil || filter.hasMultipleMonths ? filter.reportPeriodTitle : "Oylik davri"
    }

    private var sectionTitle: String { direction == .expense ? "Xarajatlar tarkibi" : "Kirimlar tarkibi" }

    var body: some View {
        let report = LedgerReport(store: store, filter: filter, kind: direction)
        let palette = categoryColors()
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.sectionGap) {
                    periodSelector(report).id("top")
                    totalsCard(report.totals)
                    if report.categories.isEmpty {
                        LedgerEmptyView(title: sectionTitle, message: direction == .expense
                                        ? "Bu davrda to‘langan chiqim yo‘q." : "Bu davrda kirim yo‘q.")
                    } else {
                        breakdownCard(report, colors: palette) { id in
                            if report.previous == nil {
                                toggleCategory(id)
                            } else if selectedID == id {
                                withAnimation { reader.scrollTo(ScrollTarget.category(id), anchor: .top) }
                            } else {
                                selectedID = id
                            }
                        }
                    }
                    if !report.changes.isEmpty, report.previous != nil {
                        changesCard(report, colors: palette)
                    }
                    LedgerUndoBar()
                }.padding(AppSpacing.pageInset)
            }
            .onChange(of: selectedID) { id in
                guard let id else { return }
                // Scroll only after the expanded rows have been laid out.
                Task { @MainActor in
                    guard selectedID == id else { return }
                    let longList = report.rows.lazy.filter { $0.categoryID == id }.prefix(6).count == 6
                    withAnimation { reader.scrollTo(ScrollTarget.category(id), anchor: longList ? .top : nil) }
                }
            }
            .onChange(of: direction) { _ in reader.scrollTo("top", anchor: .top) }
        }
        .foregroundStyle(HisobStyle.ink).background(HisobStyle.surface)
        .menuHeader(filter.reportTitle)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                ShareLink(item: reportText(report)) {
                    Image(systemName: "square.and.arrow.up")
                }.accessibilityLabel("Hisobotni ulashish")
            }
        }
        .sheet(isPresented: $showingFilters) {
            LedgerFilterSheet(initial: filter, context: .report, clear: { setFilter(store.defaultFilter) },
                              apply: { value, _ in setFilter(value) })
        }
        .sheet(item: $editor) { route in LedgerEntrySheet(entry: route.entry) }
        .toolbar(.visible, for: .navigationBar).toolbar(.hidden, for: .tabBar)
        .tint(HisobStyle.green)
    }

    private func changeDirection(_ kind: LedgerKind) {
        direction = kind
        selectedID = nil
        expanded = false
    }

    private func setFilter(_ value: LedgerFilter) {
        filter = value
        selectedID = nil
        expanded = false
    }

    private func toggleCategory(_ id: String) {
        selectedID = selectedID == id ? nil : id
    }

    private func adjacent(_ step: Int) -> LedgerFilter? {
        guard !filter.hasMultipleMonths, filter.period != .all else { return nil }
        if store.periodMode == .salary && filter.period == .month {
            return store.adjacentSalaryOverviewMonth(from: filter, step: step)
        }
        var result = filter
        if filter.period == .range {
            let days = ReportWindow(filter.start, filter.end).dayCount * step
            let calendar = LedgerDate.calendar
            guard let start = calendar.date(byAdding: .day, value: days, to: filter.start),
                  let end = calendar.date(byAdding: .day, value: days, to: filter.end),
                  LedgerMonth(start).year >= 1900, LedgerMonth(end).year <= 9999 else { return nil }
            result.start = start
            result.end = end
        } else {
            result.shift(by: step)
        }
        return result.start == filter.start ? nil : result
    }

    private func periodSelector(_ report: LedgerReport) -> some View {
        let label = filter.hasMultipleMonths || filter.period == .all ? periodTitle : report.current.title
        return HStack(spacing: 0) {
            arrow(-1)
            HStack(spacing: 8) {
                Image(systemName: "calendar").accessibilityHidden(true)
                Text(label).font(.headline).multilineTextAlignment(.center)
                    .accessibilityLabel(periodTitle).accessibilityValue(label).accessibilityIdentifier("hisob.reportPeriod")
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    .foregroundStyle(HisobStyle.secondaryInk).accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
            .onTapGesture { showingFilters = true }
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Davrni tanlash") { showingFilters = true }
            arrow(1)
        }.background(HisobStyle.card, in: RoundedRectangle(cornerRadius: 22))
    }

    private func arrow(_ step: Int) -> some View {
        let next = adjacent(step)
        return Button {
            if let next { setFilter(next) }
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(.body.weight(.semibold)).appIconTarget()
        }
        .buttonStyle(.plain).disabled(next == nil).opacity(next == nil ? 0.25 : 1)
        .accessibilityLabel(step < 0 ? "Oldingi davr" : "Keyingi davr")
    }

    private func breakdownCard(_ report: LedgerReport, colors: [String: Color],
                               select: @escaping (String) -> Void) -> some View {
        let categories = report.categories
        let selected = categories.first { $0.id == selectedID }
        let layout = textSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 16))
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                if categories.count > 4 { expanded.toggle() }
                else if let id = selected?.id ?? categories.first?.id { select(id) }
            } label: {
                HStack {
                    Text(sectionTitle).font(.title3.bold())
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.right")
                        .foregroundStyle(HisobStyle.secondaryInk).font(.subheadline)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            layout {
                donut(report, colors: colors, select: select)
                VStack(spacing: 0) {
                    ForEach(categories.prefix(expanded ? categories.count : 4)) { item in
                        if item.id != categories.first?.id { Divider() }
                        categoryButton(item, selected: item.id == selected?.id, total: report.amount,
                                       color: colors[item.id] ?? HisobStyle.green, select: select)
                    }
                    if categories.count > 4 {
                        Button(expanded ? "Yig‘ish" : "Yana \(categories.count - 4) ta") {
                            expanded.toggle()
                        }.font(.footnote.weight(.medium)).frame(minHeight: 32)
                    }
                }
            }
            if report.previous == nil, let selected {
                Divider()
                inlineEntries(selected, report: report, tint: colors[selected.id] ?? HisobStyle.green)
                    .id(ScrollTarget.category(selected.id))
            }
        }.padding(16).background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private func donut(_ report: LedgerReport, colors: [String: Color], select: @escaping (String) -> Void) -> some View {
        let slices = LedgerExpenseSlice.make(report.categories)
        let total = LedgerMoney.compact(report.amount)
        return GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let thickness = size * 0.135
            ZStack {
                ForEach(slices) { slice in
                    let gap = slices.count == 1 ? 0 : min(0.002, (slice.end - slice.start) / 5)
                    Circle().trim(from: slice.start + gap, to: slice.end - gap)
                        .stroke(colors[slice.id] ?? HisobStyle.green, lineWidth: thickness)
                        .padding(thickness / 2).rotationEffect(.degrees(-90))
                }
                VStack(spacing: 2) {
                    Text(total.suffix == "so‘m" ? total.number : total.label).font(.headline.bold())
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text("so‘m").font(.caption).foregroundStyle(HisobStyle.secondaryInk)
                }.frame(width: size * 0.67)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .onTapGesture { p in
                let dx = p.x - size / 2, dy = p.y - size / 2
                guard hypot(dx, dy) >= size / 2 - thickness - 5 else { return }
                let angle = atan2(dx, -dy) / (2 * .pi)
                if let slice = slices.first(where: { $0.end > (angle < 0 ? angle + 1 : angle) }) { select(slice.id) }
            }
        }
        .aspectRatio(1, contentMode: .fit).frame(maxWidth: 144)
        .accessibilityElement(children: .ignore).accessibilityLabel(LedgerMoney.text(report.amount) + " so‘m")
        .accessibilityIdentifier("hisob.reportTotal")
    }

    private func categoryButton(_ item: LedgerCategoryTotal, selected: Bool, total: Decimal, color: Color,
                                select: @escaping (String) -> Void) -> some View {
        let share = NSDecimalNumber(decimal: item.amount / total).doubleValue * 100
        let pct = share < 1 ? "<1%" : "\(Int(share.rounded()))%"
        return Button { select(item.id) } label: {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 10, height: 10)
                Text(item.category.displayName).lineLimit(2).minimumScaleFactor(0.8)
                    .fontWeight(selected ? .bold : .regular)
                Spacer(minLength: 0)
                Text(pct).monospacedDigit().fixedSize()
            }.font(.subheadline).frame(minHeight: 36).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(item.category.displayName).accessibilityValue(pct)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("hisob.reportCategory." + item.id)
    }

    private func changeColor(_ value: Decimal, from old: Decimal) -> Color {
        if value == old { return HisobStyle.secondaryInk }
        return (value > old) == (direction == .income) ? HisobStyle.green : HisobStyle.expense
    }

    private func changeSubtitle(current: Decimal, previous: Decimal) -> String? {
        if direction == .expense {
            // With no previous spending, the amount already appears in place of the percentage.
            return previous > 0 ? LedgerMoney.compact(current).label : nil
        }
        guard previous > 0 else { return "Oldingi davrda 0 so‘m" }
        return LedgerMoney.compact(previous).label + " → " + LedgerMoney.compact(current).label
    }

    private func changesCard(_ report: LedgerReport, colors: [String: Color]) -> some View {
        let old = Dictionary(uniqueKeysWithValues: report.previousCategories.map { ($0.id, $0.amount) })
        let new = Dictionary(uniqueKeysWithValues: report.categories.map { ($0.id, $0.amount) })
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("O‘zgarishlar").font(.title3.bold())
                Spacer()
                Text("so‘m").font(.subheadline).foregroundStyle(HisobStyle.secondaryInk)
            }.padding(.bottom, 10)
            ForEach(report.changes) { category in
                let a = old[category.id] ?? 0, b = new[category.id] ?? 0
                let tint = colors[category.id] ?? HisobStyle.green
                let isOpen = selectedID == category.id
                VStack(alignment: .leading, spacing: 0) {
                    Divider()
                    Button { toggleCategory(category.id) } label: {
                        HStack(spacing: 10) {
                            categoryIcon(category.symbol, color: tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(category.displayName).font(.body.weight(.semibold))
                                if let subtitle = changeSubtitle(current: b, previous: a) {
                                    Text(subtitle).font(.subheadline)
                                        .foregroundStyle(HisobStyle.secondaryInk).minimumScaleFactor(0.78)
                                }
                            }
                            Spacer(minLength: 0)
                            Text(LedgerReport.change(b, from: a)).monospacedDigit().bold()
                                .foregroundStyle(changeColor(b, from: a)).lineLimit(1).minimumScaleFactor(0.75)
                                .layoutPriority(1)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                                .foregroundStyle(HisobStyle.secondaryInk).rotationEffect(.degrees(isOpen ? 90 : 0))
                                .animation(.easeInOut(duration: 0.2), value: isOpen)
                                .accessibilityHidden(true)
                        }.padding(.vertical, 9).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("hisob.reportChange." + category.id)
                        .accessibilityValue(isOpen ? "Ochiq" : "Yopiq")
                    if isOpen {
                        inlineEntries(.init(category: category, amount: b), report: report, tint: tint)
                    }
                }.id(ScrollTarget.category(category.id))
            }
        }.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 6)
        .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private func totalsCard(_ totals: LedgerTotals) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                directionButton(.income, amount: totals.income)
                directionButton(.expense, amount: totals.expense)
            }
            if totals.hasLoanTransactions {
                reportRow { Text("Qarzlar farqi") } amount: { Text(LedgerMoney.signedText(totals.loanDifference) + " so‘m") }
                    .padding(.horizontal, 12)
            }
            reportRow { Text(filter.differenceTitle) } amount: { Text(LedgerMoney.signedText(totals.difference) + " so‘m").bold() }
                .padding(.horizontal, 12).padding(.bottom, 12)
        }.font(.subheadline).background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private func inlineEntries(_ selected: LedgerCategoryTotal, report: LedgerReport, tint: Color) -> some View {
        let rows = report.rows.filter { $0.categoryID == selected.id }
        let groups = Dictionary(grouping: rows, by: \.day)
        return VStack(alignment: .leading, spacing: 0) {
            if rows.isEmpty {
                Text("Bu davrda yozuv yo‘q.").font(.subheadline).foregroundStyle(HisobStyle.secondaryInk)
                    .padding(.vertical, 6)
            }
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                let dayEntries = groups[day] ?? []
                Text(LedgerDate.label(day, includeYear: !day.hasPrefix(String(LedgerMonth(filter.start).year))))
                    .font(.footnote.weight(.semibold)).foregroundStyle(HisobStyle.secondaryInk)
                    .padding(.top, 4).accessibilityAddTraits(.isHeader)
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
                    }.buttonStyle(.plain).accessibilityIdentifier("hisob.reportEntry." + entry.id.uuidString)
                }
            }
            if rows.count > 1 {
                Divider()
                reportRow {
                    Text("Jami · \(rows.count) ta yozuv")
                } amount: {
                    Text(LedgerMoney.text(selected.amount) + " so‘m").monospacedDigit()
                        .accessibilityIdentifier("hisob.reportCategoryAmount")
                }.font(.subheadline.weight(.semibold)).padding(.vertical, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 14)
        .overlay(alignment: .leading) { Capsule().fill(tint.opacity(0.45)).frame(width: 3) }
        .padding(.leading, 15).padding(.bottom, 10)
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
            changeDirection(kind)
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

    private func reportText(_ report: LedgerReport) -> String {
        let total = report.totals
        var lines = [periodTitle, report.current.title]
        for (label, amount) in [("Kirim", total.income), ("Chiqim", total.expense),
                                ("Qarzlar farqi", total.loanDifference), (filter.differenceTitle, total.difference)] {
            lines.append(label + "  " + LedgerMoney.text(amount) + " so‘m")
        }
        if let prior = report.previous {
            lines.append(prior.title + " · " + direction.title + "  " + LedgerMoney.text(report.priorAmount) + " so‘m")
        }
        if !report.changes.isEmpty {
            lines.append(sectionTitle)
            for category in report.changes {
                let current = report.categories.first { $0.id == category.id }?.amount ?? 0
                let old = report.previousCategories.first { $0.id == category.id }?.amount ?? 0
                let change = report.previous == nil ? "" : "  " + LedgerReport.change(current, from: old)
                lines.append(category.displayName + "  " + LedgerMoney.text(current) + " so‘m" + change)
            }
        }
        return lines.joined(separator: "\n")
    }
}
