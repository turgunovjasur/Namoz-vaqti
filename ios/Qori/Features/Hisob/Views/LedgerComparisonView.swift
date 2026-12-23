import SwiftUI

private extension LedgerChange {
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
    @State private var kind = LedgerKind.income

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                periodButton(.first, range: first)
                periodButton(.second, range: second)
                if let first, let second {
                    let comparison = LedgerComparison(store: store, first: first, second: second)
                    let selected = kind == .income ? comparison.income : comparison.expense
                    Text("2-davrning 1-davrga nisbatan farqi")
                        .font(.subheadline).foregroundStyle(Palette.mutedInk)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    let layout = textSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10))
                                                      : AnyLayout(HStackLayout(spacing: 10))
                    layout {
                        tile(comparison.income)
                        tile(comparison.expense)
                    }
                    if selected.categories.isEmpty {
                        Text(kind == .income ? "Ikkala davrda ham kirim yo‘q." : "Ikkala davrda ham chiqim yo‘q.")
                            .foregroundStyle(Palette.mutedInk).padding(.vertical)
                    } else {
                        breakdown(selected, first: first, second: second)
                    }
                } else {
                    ComparisonHint(text: first == nil && second == nil
                        ? "Kirim va chiqimni taqqoslash uchun har ikki davrning boshlanish va tugash sanalarini tanlang."
                        : "\(first == nil ? "1" : "2")-davrni ham tanlang. Farqlar avtomatik hisoblanadi.")
                }
            }.padding(AppSpacing.pageInset).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.paper).foregroundStyle(Palette.ink)
        .navigationTitle("Davrlarni taqqoslash").navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $editing) { period in
            ComparisonRangePicker(title: period.label, value: period == .first ? first : second,
                                  anchor: (period == .first ? second?.first : first?.last) ?? Date()) { window in
                if period == .first { first = window } else { second = window }
            }
        }
        .tint(Palette.green)
    }

    private func periodButton(_ period: Period, range: ReportWindow?) -> some View {
        Button { editing = period } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar").font(.title2).foregroundStyle(Palette.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text(period.label).font(.headline)
                    Text(range?.title ?? "Sanani tanlang").font(.subheadline).foregroundStyle(Palette.mutedInk)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.green)
            }.padding(.horizontal, 16).padding(.vertical, 10)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("hisob.compare.period.\(period.id)")
    }

    private func tile(_ section: LedgerComparison.Breakdown) -> some View {
        let active = section.kind == kind
        let amount = section.total
        let compact = LedgerMoney.compact(amount.delta, signed: true)
        let color = amount.tint(for: section.kind)
        let shape = RoundedRectangle(cornerRadius: AppRadius.card)
        return Button {
            kind = section.kind
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 3) {
                        Text(section.kind.title).font(.headline)
                        Spacer(minLength: 0)
                        amount.badge.foregroundStyle(color)
                    }.fixedSize(horizontal: false, vertical: true).lineLimit(1)
                    VStack(alignment: .leading) {
                        Text(section.kind.title).font(.headline)
                        amount.badge.foregroundStyle(color)
                    }
                }
                Text(compact.label + (compact.suffix == "so‘m" ? "" : " so‘m"))
                    .font(.title3.bold()).monospacedDigit().foregroundStyle(color)
                    .lineLimit(1).minimumScaleFactor(0.55)
                Text(LedgerMoney.compact(amount.first).label + " → " + LedgerMoney.compact(amount.second).label)
                    .font(.subheadline).foregroundStyle(Palette.mutedInk)
                    .lineLimit(1).minimumScaleFactor(0.65)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(active ? Palette.upcoming : Palette.card, in: shape)
                .overlay(shape.stroke(active ? Palette.green : Color.clear, lineWidth: 1.5))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(section.kind.title + ", " + amount.transition + " so‘m, farq "
                                + LedgerMoney.signedText(amount.delta) + " so‘m, " + amount.percent)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityIdentifier("hisob.compare." + section.kind.rawValue)
    }

    @ViewBuilder private func breakdown(_ section: LedgerComparison.Breakdown, first: ReportWindow, second: ReportWindow) -> some View {
        let delta = section.total.delta
        let word = delta > 0 ? "nega oshdi?" : delta < 0 ? "nega kamaydi?" : "o‘zgarmadi"
        Text(kind.title + " " + word).font(.title2.bold()).padding(.top, 4)
        VStack(spacing: 0) {
            ForEach(section.categories) { row in
                if row.id != section.categories.first?.id { Divider().padding(.leading, 56) }
                NavigationLink {
                    ComparisonDetails(row: row, first: first, second: second)
                } label: {
                    category(row)
                }.buttonStyle(.plain).accessibilityIdentifier("hisob.compare.category." + row.id)
            }
            HStack {
                Text("Jami farq")
                Spacer(minLength: 4)
                Text(LedgerMoney.signedText(delta) + " so‘m").monospacedDigit()
                    .foregroundStyle(section.total.tint(for: kind)).minimumScaleFactor(0.65)
            }.font(.headline).padding(14).background(Palette.upcoming)
        }.background(Palette.card).clipShape(RoundedRectangle(cornerRadius: AppRadius.card))
        if let top = section.categories.first, top.change.delta != 0 {
            let direction = top.change.delta > 0 ? "oshdi" : "kamaydi"
            ComparisonHint(text: "Eng katta farq «\(top.category.name)» bo‘yicha. Summa \(LedgerMoney.text(abs(top.change.delta))) so‘mga \(direction).")
        }
    }

    private func category(_ row: LedgerComparison.Row) -> some View {
        let amount = row.change
        let stacked = textSize >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5)) : AnyLayout(HStackLayout(spacing: 5))
        return HStack(spacing: 8) {
            ComparisonIcon(category: row.category)
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.category.displayName).font(.subheadline.weight(.semibold))
                    Text(amount.transition).font(.caption).foregroundStyle(Palette.mutedInk)
                        .lineLimit(stacked ? nil : 2).minimumScaleFactor(0.8)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: stacked ? .leading : .trailing, spacing: 2) {
                    Text(LedgerMoney.signedText(amount.delta)).font(.subheadline.bold())
                    Text(amount.percent).font(.footnote.weight(.semibold))
                }.monospacedDigit().foregroundStyle(amount.tint(for: row.category.kind))
                    .lineLimit(1).minimumScaleFactor(0.65).layoutPriority(1)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Palette.mutedInk)
        }.padding(.horizontal, 12).padding(.vertical, 10).contentShape(Rectangle())
    }
}

private struct ComparisonIcon: View {
    let category: LedgerCategory
    var body: some View {
        Image(systemName: category.symbol).font(.body.weight(.medium)).frame(width: 34, height: 34)
            .foregroundStyle(Palette.green).background(Palette.upcoming, in: RoundedRectangle(cornerRadius: 10))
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
                        .lineLimit(1).minimumScaleFactor(0.55)
                    Text(change.transition + " so‘m").foregroundStyle(Palette.mutedInk)
                }.padding().background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: AppRadius.card))
                period("1-davr", window: first, entries: row.first, total: change.first)
                period("2-davr", window: second, entries: row.second, total: change.second)
                if let note = row.noteSummary { ComparisonHint(text: note) }
            }.padding(AppSpacing.pageInset)
        }.background(Palette.paper).foregroundStyle(Palette.ink)
            .navigationTitle(row.category.displayName).navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
    }

    private func period(_ title: String, window: ReportWindow, entries: [LedgerEntry], total: Decimal) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(title).font(.title3.bold())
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
                            Picker("Oy", selection: Binding(get: { month.month }, set: {
                                month = LedgerMonth(year: month.year, month: $0)
                            })) {
                                ForEach(1...12, id: \.self) { Text(LedgerMonth.names[$0 - 1]) }
                            }
                            Picker("Yil", selection: Binding(get: { month.year }, set: {
                                month = LedgerMonth(year: $0, month: month.month)
                            })) {
                                ForEach(1900...9999, id: \.self) { Text(String($0)) }
                            }
                        }.pickerStyle(.wheel)
                        Button("Kunni tanlash") { choosingMonth = false }.font(.headline)
                    } else {
                        grid
                    }
                }
            }
            Button("Tasdiqlash") {
                if let start, let end { apply(ReportWindow(start, end)); dismiss() }
            }.buttonStyle(AppPrimaryButtonStyle()).disabled(start == nil || end == nil)
                .accessibilityIdentifier("hisob.compare.apply")
        }
        .padding(16).foregroundStyle(Palette.ink).tint(Palette.green)
        .presentationDragIndicator(.visible)
        .presentationDetents(textSize >= .xxLarge ? [.large] : [.height(570), .large])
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
        Button { month = month.shifted(by: step) } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right").appIconTarget()
        }.disabled(month.shifted(by: step) == month)
            .accessibilityLabel(step < 0 ? "Oldingi oy" : "Keyingi oy")
    }

    private var grid: some View {
        let first = calendar.startOfDay(for: LedgerDate.date(month.key + "-01")!)
        let offset = (calendar.component(.weekday, from: first) + 5) % 7
        let count = calendar.range(of: .day, in: .month, for: first)!.count
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 3) {
            ForEach(["Du", "Se", "Ch", "Pa", "Ju", "Sh", "Ya"], id: \.self) { day in
                Text(day).font(.footnote.weight(.medium)).foregroundStyle(Palette.mutedInk)
            }
            ForEach(0..<offset, id: \.self) { _ in Color.clear.frame(height: 1) }
            ForEach(1...count, id: \.self) { number in
                dayButton(number, date: calendar.date(byAdding: .day, value: number - 1, to: first)!)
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
            Text(String(number)).font(.body.weight(endpoint ? .semibold : .regular))
                .foregroundStyle(endpoint ? .white : Palette.ink)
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
