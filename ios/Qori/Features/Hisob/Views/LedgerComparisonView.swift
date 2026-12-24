import SwiftUI

private extension LedgerChange {
    func spokenLabel(_ name: String) -> String {
        "\(name), \(transition) so‘m, farq \(LedgerMoney.signedText(delta)) so‘m, \(percent)"
    }

    func tint(for kind: LedgerKind) -> Color {
        guard delta != 0 else { return Palette.mutedInk }
        return (kind == .income) == (delta > 0) ? Palette.green : HisobStyle.red
    }

    var badge: some View {
        Text(percent).font(.footnote.weight(.semibold)).monospacedDigit()
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(.quaternary, in: Capsule())
    }
}

private struct ComparisonHint: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lightbulb").foregroundStyle(Palette.green).accessibilityHidden(true)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.green.opacity(0.06), in: RoundedRectangle(cornerRadius: AppRadius.card))
    }
}

struct LedgerComparisonView: View {
    private enum Period: Int, Identifiable {
        case first = 1, second
        var id: Int { rawValue }
        var label: String { "\(rawValue)-davr" }
    }
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var first: ReportWindow?
    @State private var second: ReportWindow?
    @State private var editing: Period?
    @State private var selection: LedgerKind?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        periodButton(.first, range: first)
                        Divider().padding(.leading, 14)
                        periodButton(.second, range: second)
                    }
                    if let first, let second {
                        Button {
                            self.first = second
                            self.second = first
                        } label: {
                            Image(systemName: "arrow.up.arrow.down").font(.body.bold())
                                .frame(width: 44, height: 44).background(Palette.upcoming, in: Circle())
                        }.foregroundStyle(Palette.green).padding(.trailing, 10)
                            .accessibilityLabel("Davrlar o‘rnini almashtirish")
                            .accessibilityIdentifier("hisob.compare.swap")
                    }
                }.background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                if let first, let second {
                    results(first: first, second: second)
                } else {
                    if first == nil && second == nil {
                        Text("Tezkor taqqoslash").font(.title3.bold()).padding(.top, 8)
                        Text("Oxirgi 7 yoki 30 kunni avvalgi shuncha kun bilan solishtiring.")
                            .font(.subheadline).foregroundStyle(Palette.mutedInk)
                        VStack(spacing: 0) {
                            shortcut(7)
                            Divider().padding(.leading, 14)
                            shortcut(30)
                        }.background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    } else {
                        ComparisonHint(text: "\(first == nil ? "1" : "2")-davrni ham tanlang. Farqlar avtomatik hisoblanadi.")
                    }
                }
            }.padding(AppSpacing.pageInset).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.paper).foregroundStyle(Palette.ink)
        .navigationTitle("Davrlarni taqqoslash").navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if first != nil || second != nil {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        first = nil
                        second = nil
                        selection = nil
                    } label: { Image(systemName: "arrow.counterclockwise") }
                        .accessibilityLabel("Davrlarni qayta tanlash").accessibilityIdentifier("hisob.compare.reset")
                }
            }
        }
        .sheet(item: $editing) { period in
            ComparisonRangePicker(title: period.label, value: period == .first ? first : second,
                                  anchor: (period == .first ? second?.first : first?.last) ?? Date()) { window in
                if period == .first { first = window } else { second = window }
            }
        }
        .tint(Palette.green)
    }

    private func shortcut(_ days: Int) -> some View {
        let pair = ReportWindow.recentPair(days: days)
        return Button {
            first = pair.first
            second = pair.second
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Oxirgi \(days) kun").font(.headline)
                    Text(pair.first.label + " → " + pair.second.label)
                        .font(.subheadline).foregroundStyle(Palette.mutedInk)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Palette.green)
            }.padding(14).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("hisob.compare.recent.\(days)")
    }

    @ViewBuilder private func results(first: ReportWindow, second: ReportWindow) -> some View {
        let comparison = LedgerComparison(store: store, first: first, second: second)
        let kind = selection ?? (comparison.income.categories.isEmpty ? LedgerKind.expense : .income)
        let selected = kind == .income ? comparison.income : comparison.expense
        let notes = first.comparisonNotes(with: second)
        if !notes.isEmpty { ComparisonHint(text: notes.joined(separator: " ")) }
        if comparison.income.categories.isEmpty && comparison.expense.categories.isEmpty {
            LedgerEmptyView(title: "Kirim va chiqim yo‘q", message: "Boshqa sanalarni tanlang. Qarzlar va rejalashtirilgan yozuvlar hisobga olinmaydi.")
        } else {
            Text("2-davrning 1-davrga nisbatan farqi")
                .font(.subheadline).foregroundStyle(Palette.mutedInk)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            let wide = comparison.income.total.needsWideTile || comparison.expense.total.needsWideTile
            let layout = textSize >= .xLarge || wide ? AnyLayout(VStackLayout(spacing: 10))
                                               : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            layout {
                tile(comparison.income, active: kind == .income)
                tile(comparison.expense, active: kind == .expense)
            }
            if selected.categories.isEmpty {
                ComparisonHint(text: kind == .income ? "Ikkala davrda ham kirim yo‘q." : "Ikkala davrda ham chiqim yo‘q.")
            } else {
                if first.dayCount != second.dayCount {
                    let average = selected.total.dailyAverage(firstDays: first.dayCount, secondDays: second.dayCount)
                    Text("Kunlik o‘rtacha " + kind.title.lowercased() + " · " + average.transition + " so‘m")
                        .font(.subheadline.weight(.medium)).monospacedDigit()
                }
                breakdown(selected, first: first, second: second)
            }
            Text("Qarzlar va rejalashtirilgan yozuvlar hisobga olinmaydi.")
                .font(.footnote).foregroundStyle(Palette.mutedInk)
        }
    }

    private func periodButton(_ period: Period, range: ReportWindow?) -> some View {
        Button { editing = period } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar").font(.title2).foregroundStyle(Palette.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text(period.label + (range.map { " · \($0.dayCount) kun" } ?? ""))
                        .font(.subheadline).foregroundStyle(Palette.mutedInk)
                    Text(range?.title ?? "Sanalarni tanlang").font(.body.weight(.semibold))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.mutedInk)
            }.padding(.horizontal, 14).padding(.vertical, 10).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("hisob.compare.period.\(period.id)")
    }

    private func tile(_ section: LedgerComparison.Breakdown, active: Bool) -> some View {
        let amount = section.total
        let color = amount.tint(for: section.kind)
        let shape = RoundedRectangle(cornerRadius: AppRadius.card)
        let maximum = max(amount.first, amount.second)
        return Button { selection = section.kind } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(section.kind.title).font(.headline)
                    Spacer(minLength: 2)
                    Image(systemName: active ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(active ? Palette.green : Palette.mutedInk)
                }
                Text(LedgerMoney.signedText(amount.delta) + " so‘m")
                    .font(.title3.bold()).monospacedDigit().foregroundStyle(color)
                    .fixedSize(horizontal: false, vertical: true)
                amount.badge.foregroundStyle(color)
                bar(1, amount.first, maximum, Palette.mutedInk)
                bar(2, amount.second, maximum, Palette.green)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(active ? Palette.upcoming : Palette.card, in: shape)
                .overlay(shape.stroke(active ? Palette.green : Color.clear, lineWidth: 1.5))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(amount.spokenLabel(section.kind.title))
            .accessibilityHint("Kategoriyalar bo‘yicha farqlarni ko‘rsatadi")
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityIdentifier("hisob.compare." + section.kind.rawValue)
    }

    private func bar(_ period: Int, _ value: Decimal, _ maximum: Decimal, _ tint: Color) -> some View {
        let ratio = maximum == 0 ? 0 : NSDecimalNumber(decimal: value / maximum).doubleValue
        return VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 3) {
                    Text("\(period)-davr").foregroundStyle(Palette.mutedInk).fixedSize()
                    Spacer(minLength: 0)
                    Text(LedgerMoney.text(value)).fixedSize()
                }
                Text("\(period)-davr · " + LedgerMoney.text(value))
            }.font(.footnote).monospacedDigit()
            GeometryReader { proxy in
                Capsule().fill(tint).frame(width: proxy.size.width * CGFloat(ratio))
            }.frame(height: 5).background(Palette.mutedInk.opacity(0.12), in: Capsule())
        }.padding(.top, 3)
    }

    @ViewBuilder private func breakdown(_ section: LedgerComparison.Breakdown, first: ReportWindow, second: ReportWindow) -> some View {
        let kind = section.kind
        let delta = section.total.delta
        let word = delta > 0 ? "nega oshdi?" : delta < 0 ? "nega kamaydi?" : "o‘zgarmadi"
        Text(kind.title + " " + word).font(.title2.bold()).padding(.top, 4)
        if let explanation = section.explanation { ComparisonHint(text: explanation) }
        VStack(spacing: 0) {
            ForEach(section.categories) { row in
                if row.id != section.categories.first?.id { Divider().padding(.leading, 56) }
                NavigationLink {
                    ComparisonDetails(row: row, first: first, second: second)
                } label: {
                    category(row)
                }.buttonStyle(.plain)
                    .accessibilityLabel(row.change.spokenLabel(row.category.displayName))
                    .accessibilityHint("Ikkala davrdagi yozuvlarni ko‘rsatadi")
                    .accessibilityIdentifier("hisob.compare.category." + row.id)
            }
            HStack {
                Text("Jami farq")
                Spacer(minLength: 4)
                Text(LedgerMoney.signedText(delta) + " so‘m").monospacedDigit()
                    .foregroundStyle(section.total.tint(for: kind)).minimumScaleFactor(0.65)
            }.font(.headline).padding(14).background(Palette.upcoming)
        }.background(Palette.card).clipShape(RoundedRectangle(cornerRadius: AppRadius.card))
        if section.categories.contains(where: { $0.change.first == 0 }) {
            Text("«Yangi» belgisi 1-davrda summa nol bo‘lganini bildiradi. Bunda foiz hisoblanmaydi.")
                .font(.footnote).foregroundStyle(Palette.mutedInk)
        }
    }

    private func category(_ row: LedgerComparison.Row) -> some View {
        let amount = row.change
        let stacked = textSize >= .xLarge || amount.transition.count > 23 || amount.percent.count > 10
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5)) : AnyLayout(HStackLayout(spacing: 5))
        return HStack(spacing: 8) {
            ComparisonIcon(category: row.category)
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.category.displayName).font(.subheadline.weight(.semibold))
                    Text(amount.transition).font(.caption).foregroundStyle(Palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: stacked ? .leading : .trailing, spacing: 2) {
                    Text(LedgerMoney.signedText(amount.delta)).font(.subheadline.bold())
                    Text(amount.percent).font(.footnote.weight(.semibold))
                }.monospacedDigit().foregroundStyle(amount.tint(for: row.category.kind))
                    .lineLimit(stacked ? nil : 1).minimumScaleFactor(0.85).layoutPriority(1)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Palette.mutedInk)
        }.padding(.horizontal, 12).padding(.vertical, 10).contentShape(Rectangle())
    }
}

private struct ComparisonIcon: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.colorScheme) private var scheme
    let category: LedgerCategory
    var body: some View {
        let color = HisobStyle.categoryAccent(category, in: store.state.categories, scheme: scheme, fallback: Palette.green)
        Image(systemName: category.symbol).font(.body.weight(.medium)).frame(width: 34, height: 34)
            .foregroundStyle(color).background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}

private struct ComparisonDetails: View {
    let row: LedgerComparison.Row
    let first: ReportWindow
    let second: ReportWindow

    var body: some View {
        let change = row.change
        let tint = change.tint(for: row.category.kind)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.sectionGap) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                    Text("2-davrdagi farq").font(.headline)
                        Spacer()
                        change.badge.foregroundStyle(tint)
                    }
                    Text(LedgerMoney.signedText(change.delta) + " so‘m")
                        .monospacedDigit().font(.largeTitle.bold()).foregroundStyle(tint)
                        .lineLimit(2).minimumScaleFactor(0.75)
                    Text(change.transition + " so‘m").foregroundStyle(Palette.mutedInk)
                }.padding().background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: AppRadius.card))
                if let note = row.noteSummary { ComparisonHint(text: note) }
                period("1-davr", window: first, entries: row.first, total: change.first)
                period("2-davr", window: second, entries: row.second, total: change.second)
            }.padding(AppSpacing.pageInset)
        }.background(Palette.paper).foregroundStyle(Palette.ink)
            .navigationTitle(row.category.displayName).navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
    }

    private func period(_ title: String, window: ReportWindow, entries: [LedgerEntry], total: Decimal) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(title + " · \(entries.count) ta yozuv").font(.headline)
                Spacer()
                Text(window.title).font(.subheadline).foregroundStyle(Palette.mutedInk)
            }
            VStack(spacing: 0) {
                if entries.isEmpty {
                    Text("Yozuvlar yo‘q").foregroundStyle(Palette.mutedInk).padding(.vertical, 12)
                }
                ForEach(entries) { entry in
                    HStack(spacing: 10) {
                        ComparisonIcon(category: row.category)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.note.isEmpty ? row.category.name : entry.note).font(.body.weight(.medium))
                            Text(LedgerDate.shortLabel(entry.day, includeYear: LedgerMonth(window.first).year != LedgerMonth(window.last).year))
                                .font(.caption).foregroundStyle(Palette.mutedInk)
                        }
                        Spacer(minLength: 2)
                        Text(LedgerMoney.text(Decimal(entry.amount))).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.65).layoutPriority(1)
                    }.padding(.vertical, 12)
                    Divider()
                }
                HStack {
                    Text("Jami")
                    Spacer()
                    Text(LedgerMoney.text(total) + " so‘m").monospacedDigit().minimumScaleFactor(0.65)
                }.font(.headline).padding(.vertical, 12)
            }.padding(.horizontal, 14).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        }
    }
}

/// A draft belongs to just one period. Dismissing the sheet leaves both applied periods untouched.
private struct ComparisonRangePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    let title: String
    let apply: (ReportWindow) -> Void
    @State private var start: Date?
    @State private var end: Date?
    @State private var choosingEnd = false
    @State private var month: LedgerMonth
    @State private var choosingMonth = false
    private let calendar = LedgerDate.calendar

    init(title: String, value: ReportWindow?, anchor: Date, apply: @escaping (ReportWindow) -> Void) {
        self.title = title
        self.apply = apply
        _start = State(initialValue: value?.first)
        _end = State(initialValue: value?.last)
        _month = State(initialValue: LedgerMonth(value?.first ?? anchor))
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").appIconTarget() }
                    .accessibilityLabel("Yopish")
            }
            ScrollView {
                VStack(spacing: 12) {
                    let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
                    layout {
                        field("Boshlanishi", day: start, isEnd: false)
                        field("Tugashi", day: end, isEnd: true)
                    }
                    HStack {
                        arrow(-1)
                        Spacer()
                        Button { choosingMonth.toggle() } label: {
                            HStack {
                                Text(month.title).font(.headline)
                                Image(systemName: choosingMonth ? "chevron.up" : "chevron.down").font(.caption.bold())
                            }.frame(minHeight: 44)
                        }
                        Spacer()
                        arrow(1)
                    }
                    if choosingMonth {
                        HStack(spacing: 0) {
                            let minimum = choosingEnd ? start.map { LedgerMonth($0) } : nil
                            let minMonth = minimum?.year == month.year ? minimum?.month ?? 1 : 1
                            Picker("Oy", selection: Binding(get: { month.month }, set: {
                                month = LedgerMonth(year: month.year, month: $0)
                            })) {
                                ForEach(minMonth...12, id: \.self) { Text(LedgerMonth.names[$0 - 1]) }
                            }
                            Picker("Yil", selection: Binding(get: { month.year }, set: {
                                let lower = minimum?.year == $0 ? minimum?.month ?? 1 : 1
                                month = LedgerMonth(year: $0, month: max(lower, month.month))
                            })) {
                                ForEach((minimum?.year ?? 1900)...9999, id: \.self) { Text(String($0)) }
                            }
                        }.pickerStyle(.wheel)
                        Button("Kunni tanlash") { choosingMonth = false }.font(.headline)
                    } else {
                        grid
                    }
                }
            }
            if let start, let end {
                Text("\(ReportWindow(start, end).dayCount) kun tanlandi")
                    .font(.subheadline).foregroundStyle(Palette.mutedInk)
            } else if choosingEnd {
                Text("Tugash sanasini tanlang").font(.subheadline).foregroundStyle(Palette.mutedInk)
            }
            Button("Tasdiqlash") {
                if let start, let end { apply(ReportWindow(start, end)); dismiss() }
            }.buttonStyle(AppPrimaryButtonStyle()).disabled(choosingMonth || start == nil || end == nil)
                .accessibilityIdentifier("hisob.compare.apply")
        }
        .padding(16).foregroundStyle(Palette.ink).tint(Palette.green)
        .presentationDragIndicator(.visible)
        .presentationDetents(textSize >= .xLarge ? [.large] : [.height(610), .large])
    }

    private func field(_ label: String, day: Date?, isEnd: Bool) -> some View {
        let active = choosingEnd == isEnd
        let box = RoundedRectangle(cornerRadius: AppRadius.control)
        return Button {
            choosingEnd = isEnd
            choosingMonth = false
            if let date = day ?? start { month = LedgerMonth(date) }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(label).font(.caption).foregroundStyle(Palette.mutedInk)
                Text(day.map { LedgerDate.shortLabel(LedgerDate.key($0), includeYear: true) } ?? "Tanlang")
                    .font(.subheadline.weight(.semibold))
            }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                .background(active ? Palette.upcoming : Palette.card, in: box)
                .overlay(box.stroke(active ? Palette.green : Palette.mutedInk.opacity(0.25)))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(isEnd && start == nil)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityIdentifier(isEnd ? "hisob.compare.end" : "hisob.compare.start")
    }

    private func arrow(_ step: Int) -> some View {
        let target = month.shifted(by: step)
        let beforeStart = choosingEnd && start.map { target.key < LedgerMonth($0).key } == true
        return Button { month = target } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right").appIconTarget()
        }.disabled(target == month || (step < 0 && beforeStart))
            .accessibilityLabel(step < 0 ? "Oldingi oy" : "Keyingi oy")
    }

    private var grid: some View {
        let grid = month.mondayFirstGrid
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 3) {
            ForEach(["Du", "Se", "Ch", "Pa", "Ju", "Sh", "Ya"], id: \.self) { day in
                Text(day).font(.footnote.weight(.medium)).foregroundStyle(Palette.mutedInk)
            }
            ForEach(grid.slots, id: \.self) { number in
                if number > 0 {
                    dayButton(number, date: calendar.date(byAdding: .day, value: number - 1, to: grid.first)!)
                } else {
                    Color.clear.frame(height: 1).accessibilityHidden(true)
                }
            }
        }
    }

    private func dayButton(_ number: Int, date: Date) -> some View {
        let endpoint = date == start || date == end
        let inside = start.map { $0 <= date } == true && end.map { $0 >= date } == true
        let disabled = choosingEnd && start.map { $0 > date } == true
        return Button {
            if choosingEnd {
                end = date
            } else {
                start = date
                end = nil
                choosingEnd = true
            }
        } label: {
            Text(String(number)).font(.body.weight(endpoint || calendar.isDateInToday(date) ? .semibold : .regular))
                .foregroundStyle(endpoint ? .white : calendar.isDateInToday(date) ? Palette.green : Palette.ink)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background { if endpoint { Circle().fill(Palette.buttonGreen).padding(2) } }
                .background {
                    if inside {
                        HStack(spacing: 0) {
                            (date == start ? Color.clear : Palette.upcoming)
                            (date == end ? Color.clear : Palette.upcoming)
                        }.frame(height: 36)
                    }
                }.contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(disabled).opacity(disabled ? 0.3 : 1)
            .accessibilityLabel(LedgerDate.label(LedgerDate.key(date)))
            .accessibilityAddTraits(endpoint ? .isSelected : [])
            .accessibilityIdentifier("hisob.compare.day.\(number)")
    }
}
