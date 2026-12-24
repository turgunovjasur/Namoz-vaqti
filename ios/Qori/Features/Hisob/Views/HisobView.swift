import SwiftUI

enum HisobStyle {
    private static func light(_ light: Color, dark: Color) -> Color {
        let day = UIColor(light), night = UIColor(dark)
        return Color(uiColor: UIColor { traits in
            (traits.userInterfaceStyle == .dark ? night : day).resolvedColor(with: traits)
        })
    }

    static let surface = Palette.paper
    static let card = Palette.card
    static let ink = Palette.ink
    static let secondaryInk = Palette.mutedInk
    static let green = Palette.green
    static let mint = Palette.upcoming
    static let summaryCard = light(card, dark: mint)
    static let expense = light(weekend, dark: red)

    private static let swatches: [(light: UInt32, dark: UInt32)] = [
        (0x755294, 0xBEA0D9), (0x35639A, 0x74A9D7), (0x55549C, 0xAC9DD7), (0x9F542D, 0xF1AE83),
        (0x16756F, 0x58BDAA), (0x9D4965, 0xE295AE), (0x586C33, 0xA5BE82), (0x336F85, 0x8DC0CD),
        (0x926411, 0xE9C45D), (0xAA473A, 0xFA9385), (0x2D7453, 0x76D698), (0x5C6082, 0xA7B3DF)
    ]

    static func categoryColor(at index: Int, scheme: ColorScheme) -> Color {
        let swatch = swatches[index % swatches.count]
        let rgb = scheme == .light ? swatch.light : swatch.dark
        return Color(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 0xFF) / 255,
                     blue: Double(rgb & 0xFF) / 255)
    }

    static func categoryAccent(_ category: LedgerCategory?, in all: [LedgerCategory], scheme: ColorScheme,
                               fallback: Color) -> Color {
        guard scheme == .light, let category, !category.isLoan else { return fallback }
        let siblings = all.lazy.filter { $0.kind == category.kind && !$0.isLoan }
        guard let index = siblings.enumerated().first(where: { $0.element.id == category.id })?.offset else { return fallback }
        return categoryColor(at: index, scheme: scheme)
    }

    static let red = Palette.adaptive(
        UIColor(red: 0.75, green: 0.16, blue: 0.18, alpha: 1),
        UIColor(red: 1, green: 0.52, blue: 0.52, alpha: 1))
    static func loanColor(_ amount: Decimal) -> Color {
        if amount == 0 { return .secondary }
        return amount > 0 ? green : red
    }
    static let weekend = Palette.adaptive(
        UIColor(red: 0.58, green: 0.28, blue: 0.06, alpha: 1),
        UIColor(red: 1, green: 0.68, blue: 0.36, alpha: 1))
}

/// Native segmented control with the app's accent and adaptive label contrast.
struct LedgerSegments: UIViewRepresentable {
    let title: String
    let choices: [LedgerKind]
    @Binding var selection: LedgerKind
    let caption: (LedgerKind) -> String

    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection, choices: choices) }

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl(items: choices.map(caption))
        control.setTitleTextAttributes([.foregroundColor: UIColor(HisobStyle.ink)], for: .normal)
        control.selectedSegmentTintColor = UIColor(Palette.green)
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
        var selection: Binding<LedgerKind>
        let choices: [LedgerKind]

        init(selection: Binding<LedgerKind>, choices: [LedgerKind]) {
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
    @State private var addButtonFrame = CGRect.zero
    @State private var selectedDraft: LedgerVoiceDraft?
    @State private var showsVoiceInbox = false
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
                        LedgerPeriodSelector(filter: $filter)
                        balanceCard(entries: entries)
                        if #available(iOS 18.0, *), !store.voiceDrafts.isEmpty {
                            Button { showsVoiceInbox = true } label: {
                                HStack {
                                    Label("Qoralamalar", systemImage: "waveform").font(.headline)
                                    Spacer()
                                    Text("\(store.voiceDrafts.count) ta").monospacedDigit()
                                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                                }.padding(.horizontal, 14).frame(minHeight: AppControl.minimumHeight)
                                    .background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.control))
                            }.buttonStyle(.plain).foregroundStyle(HisobStyle.green)
                                .accessibilityIdentifier("hisob.voice.inbox")
                        }
                        summary(LedgerTotals(entries))
                        if let issue = loanAlerts.issue {
                            Label(issue, systemImage: "bell.badge").font(.footnote).foregroundStyle(HisobStyle.secondaryInk)
                        }
                        Section {
                            if showsEntries {
                                let history = entries.filter { $0.loanID == nil }
                                if history.isEmpty {
                                    LedgerEmptyView(title: filter.paySelection == nil ? "Bu oyda yozuvlar yo‘q" : "Bu davrda yozuvlar yo‘q", message: "Kirim yoki chiqimni kiritish uchun «+» tugmasini bosing.")
                                } else {
                                    LedgerEntryGroups(entries: history, addButtonFrame: addButtonFrame, onOpen: { editor = .init(entry: $0) })
                                }
                            }
                        } header: {
                            NavigationLink { LedgerHistoryView(initial: store.defaultFilter) } label: {
                                HStack {
                                    Text("Yozuvlar tarixi").font(.title2.bold())
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.subheadline.weight(.semibold))
                                }.foregroundStyle(HisobStyle.ink).contentShape(Rectangle())
                            }
                            .padding(.vertical, 10)
                            .background(HisobStyle.surface)
                        }
                    }
                }.padding(AppSpacing.pageInset)
            }
            .background(HisobStyle.surface)
            .menuHeader(AppModule.hisob.title, module: .hisob)
            .toolbar {
                AppToolbarActions {
                    NavigationLink { LedgerReportView(filter: filter) } label: {
                        headerIcon("chart.bar")
                    }.accessibilityLabel(filter.reportTitle)
                    NavigationLink { LedgerComparisonView() } label: {
                        headerIcon("arrow.left.arrow.right")
                    }.accessibilityLabel("Davrlarni taqqoslash")
                        .accessibilityIdentifier("hisob.compare")
                        .disabled(!store.isAvailable)
                    Button { settings = true } label: {
                        headerIcon("slider.horizontal.3")
                    }.accessibilityLabel("Hisob sozlamalari")
                }
            }
            .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
                VStack(alignment: .trailing, spacing: 10) {
                    LedgerUndoBar()
                    Button { editor = .init() } label: {
                        Label("Yozuv qo‘shish", systemImage: "plus")
                            .labelStyle(.iconOnly)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: AppControl.primaryHeight, height: AppControl.primaryHeight)
                            .background(Palette.buttonGreen, in: Circle())
                            .contentShape(Circle())
                    }.buttonStyle(.plain).disabled(!store.isAvailable)
                        .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
                        .accessibilityIdentifier("hisob.add")
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { addButtonFrame = $0 }
                }
                .padding(.horizontal, AppSpacing.pageInset).padding(.vertical, 8)
            }
            .onAppear { applyMode(); openWidgetEntry() }
            .onChange(of: store.periodMode) { _ in applyMode() }
            .onChange(of: menus.pendingLedgerEntry) { _ in openWidgetEntry() }
            .sheet(item: $editor) { route in LedgerEntrySheet(entry: route.entry) }
            .navigationDestination(isPresented: $showsVoiceInbox) {
                if #available(iOS 18.0, *) { LedgerVoiceInbox(openDraft: $selectedDraft) }
            }
            .onChange(of: menus.pendingLedgerDraft) { _ in openWidgetEntry() }
            .sheet(isPresented: $settings) { LedgerSettingsView() }
            .sheet(isPresented: $balanceHelp) { balanceBreakdown }
            .tint(HisobStyle.green)
        }
    }
    private func headerIcon(_ symbol: String) -> some View {
        Image(systemName: symbol).resizable().scaledToFit()
            .frame(width: 22, height: 21)
            .appIconTarget()
    }

    private func balanceCard(entries: [LedgerEntry]) -> some View {
        let balance = store.closingBalance(for: filter).amount
        let planned = LedgerTotals(entries).planned
        let available = balance - planned
        let balanceText = LedgerMoney.text(balance) + " so‘m"
        let plannedText = LedgerMoney.text(planned) + " so‘m"
        let amountLayout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                                                       : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 6) {
            Text("Sarflash mumkin").font(.subheadline.weight(.medium)).foregroundStyle(HisobStyle.secondaryInk)
            (Text(LedgerMoney.text(available)).font(.largeTitle.bold()) + Text(" so‘m").font(.title3))
                .monospacedDigit().foregroundStyle(available < 0 ? HisobStyle.red : HisobStyle.green)
                .lineLimit(1).minimumScaleFactor(0.5)
                .accessibilityIdentifier("hisob.available")
            Divider().padding(.top, 6)
            HStack(spacing: 4) {
                amountLayout {
                    Text("Umumiy qoldiq").frame(maxWidth: .infinity, alignment: .leading)
                    amountColumn(balanceText, matching: plannedText, id: "hisob.balance")
                }
                Button { balanceHelp = true } label: { Image(systemName: "info.circle").appIconTarget() }
                    .accessibilityLabel("Umumiy qoldiq qanday hisoblanadi?")
            }
            if planned > 0 {
                NavigationLink {
                    LedgerHistoryView(initial: filter, plannedOnly: true)
                } label: {
                    HStack(spacing: 4) {
                        amountLayout {
                            Text("Rejalashtirilgan chiqim").frame(maxWidth: .infinity, alignment: .leading)
                            amountColumn(plannedText, matching: balanceText, id: "hisob.plannedAmount")
                        }
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).appIconTarget()
                    }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("hisob.plannedHistory")
            }
        }.font(.subheadline).foregroundStyle(HisobStyle.ink).padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private func amountColumn(_ amount: String, matching other: String, id: String) -> some View {
        ZStack(alignment: .leading) {
            Text(other).hidden().accessibilityHidden(true)
            Text(amount).accessibilityIdentifier(id)
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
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
                }.listRowBackground(HisobStyle.summaryCard)
                Section {
                    balanceRow("Boshlang‘ich qoldiq", Decimal(store.state.openingBalance))
                    balanceRow("Jami kirim", totals.income, sign: "+")
                    balanceRow("Jami chiqim", totals.expense, sign: "−")
                    if totals.loanIn > 0 { balanceRow("Qarz bo‘yicha kelgan pul", totals.loanIn, sign: "+") }
                    if totals.loanOut > 0 { balanceRow("Qarz bo‘yicha berilgan pul", totals.loanOut, sign: "−") }
                }
                .listRowBackground(HisobStyle.card)
            }
            .groupedPageSpacing().scrollContentBackground(.hidden).background(HisobStyle.surface)
            .formHeader("Umumiy qoldiq", hasTrailingAction: false)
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
        if let id = menus.pendingLedgerDraft {
            menus.pendingLedgerDraft = nil
            if let draft = store.voiceDrafts.first(where: { $0.id == id }) {
                selectedDraft = draft
                showsVoiceInbox = true
            }
            return
        }
        guard menus.pendingLedgerEntry, menus.preferences.contains(.hisob) else { return }
        menus.pendingLedgerEntry = false
        if store.isAvailable { editor = .init() }
    }
    private func summary(_ total: LedgerTotals) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                summaryValue("Kirim", total.income, sign: "+", color: HisobStyle.green)
                Spacer(minLength: 12)
                summaryValue("Chiqim", total.expense, sign: "−", color: HisobStyle.expense)
            }
            VStack(alignment: .leading, spacing: 4) {
                summaryValue("Kirim", total.income, sign: "+", color: HisobStyle.green)
                summaryValue("Chiqim", total.expense, sign: "−", color: HisobStyle.expense)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryValue(_ title: String, _ amount: Decimal, sign: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Text(title).foregroundStyle(HisobStyle.secondaryInk)
            Text((amount == 0 ? "" : sign) + LedgerMoney.text(amount))
                .fontWeight(.semibold).monospacedDigit().foregroundStyle(color)
        }.font(.subheadline).fixedSize(horizontal: true, vertical: false)
    }
}

struct LedgerPeriodSelector: View {
    @EnvironmentObject private var store: LedgerStore
    @Binding var filter: LedgerFilter
    private var cycle: LedgerPayCycle? { store.cycle(for: filter.paySelection) }

    private let arrowWidth: CGFloat = 48

    var body: some View {
        let multiple = filter.hasMultipleMonths
        let periodTitle = filter.reportPeriodTitle
        let monthTitle = cycle?.displayTitle ?? (filter.paySelection == nil || multiple ? periodTitle : "Oylik davri")
        let emptySalary = filter.paySelection != nil && store.payCycles.isEmpty
        let caption = cycle?.dateCaption ?? (filter.paySelection == nil || multiple ? nil :
            (emptySalary ? "Birinchi oylik tushumini kiriting" : "Birinchi oylik hali boshlanmagan"))
        let supportsArrows = !multiple && filter.period != .range && filter.period != .all
        let previous = supportsArrows ? adjacentPeriod(-1) : nil
        let next = supportsArrows ? adjacentPeriod(1) : nil
        let hasArrow = previous != nil || next != nil
        let label = VStack(spacing: 3) {
            Text(monthTitle).font(.headline)
            if let caption { Text(caption).font(.footnote).foregroundStyle(HisobStyle.secondaryInk) }
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 8).padding(.horizontal, 6)
        .padding(.leading, previous == nil && hasArrow ? arrowWidth : 0)
        .padding(.trailing, next == nil && hasArrow ? arrowWidth : 0)
        .frame(maxWidth: .infinity, minHeight: 48)

        label.accessibilityElement(children: .ignore).accessibilityAddTraits(.isStaticText)
            .accessibilityLabel(monthTitle).accessibilityValue(caption ?? "")
            .accessibilityIdentifier("hisob.month")
            .padding(.leading, previous == nil ? 0 : arrowWidth)
            .padding(.trailing, next == nil ? 0 : arrowWidth)
            .overlay(alignment: .leading) {
                if let previous { arrow(-1, target: previous) }
            }
            .overlay(alignment: .trailing) {
                if let next { arrow(1, target: next) }
            }
            .background(HisobStyle.card)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.card))
            .foregroundStyle(HisobStyle.ink)

    }

    private func arrow(_ step: Int, target: LedgerFilter) -> some View {
        Button {
            InputKeyboard.dismiss()
            filter = target
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(.body.weight(.semibold)).foregroundStyle(HisobStyle.green)
                .frame(width: arrowWidth).frame(maxHeight: .infinity)
                .background(HisobStyle.green.opacity(0.06))
                .overlay(alignment: step < 0 ? .trailing : .leading) { Rectangle().fill(HisobStyle.green.opacity(0.15)).frame(width: 1) }
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel((step < 0 ? "Oldingi " : "Keyingi ") +
                                (filter.period == .day ? "kun" : filter.period.rawValue.lowercased()))
    }

    private func adjacentPeriod(_ step: Int) -> LedgerFilter? {
        if store.periodMode == .salary, filter.period == .month {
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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        let category = store.category(entry.categoryID)
        let incoming = entry.kind == .income
        let color = incoming ? HisobStyle.green : HisobStyle.expense
        let iconColor = HisobStyle.categoryAccent(category, in: store.state.categories, scheme: colorScheme, fallback: color)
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
                .frame(width: 32, height: 32).foregroundStyle(iconColor)
                .background(iconColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.body.weight(.medium)).foregroundStyle(HisobStyle.ink).lineLimit(2)
                    .accessibilityLabel(entry.isLoan ? (entry.note.isEmpty ? entry.loanTitle : entry.note + ", " + entry.loanTitle) : title)
                if let loan {
                    if store.remaining(loan) > 0, let due = loan.dueDay {
                        let date = LedgerDate.label(due, includeYear: due.prefix(4) != loan.day.prefix(4))
                        Text("Qaytarish muddati · " + date)
                            .font(.caption).foregroundStyle(HisobStyle.secondaryInk)
                            .accessibilityLabel("Qaytarish sanasi " + LedgerDate.label(due))
                    } else if !entry.note.isEmpty {
                        Text("Qarz").font(.caption).foregroundStyle(HisobStyle.secondaryInk)
                    }
                } else if !entry.note.isEmpty || category?.isArchived == true {
                    Text(category?.displayName ?? "Boshqa").font(.caption).foregroundStyle(HisobStyle.secondaryInk)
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

struct LedgerDayHeader: View {
    let day: String

    var body: some View {
        let today = day == LedgerDate.key(Date())
        Text((today ? "Bugun · " : "") + LedgerDate.label(day))
            .font(.subheadline.weight(.semibold)).textCase(nil)
            .foregroundStyle(HisobStyle.secondaryInk)
            .padding(.horizontal, 12)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("hisob.day.\(day)")
    }
}

struct LedgerDayTotal: View {
    private let day: String
    private let totals: LedgerTotals

    init?(entries: [LedgerEntry]) {
        let transactions = entries.filter { !$0.isPlanned }
        guard transactions.count > 1 else { return nil }
        day = transactions[0].day
        totals = LedgerTotals(transactions)
    }

    var body: some View {
        VStack(spacing: 8) {
            if totals.income > 0 || totals.expense > 0 {
                row(incoming: totals.income, outgoing: totals.expense, isLoan: false)
            }
            if totals.hasLoanTransactions {
                row(incoming: totals.loanIn, outgoing: totals.loanOut, isLoan: true)
            }
        }
        .font(.subheadline.bold()).padding(.vertical, 10)
    }

    private func row(incoming: Decimal, outgoing: Decimal, isLoan: Bool) -> some View {
        let title = isLoan ? "Jami qarz" : "Jami"
        let income = incoming > 0 ? LedgerMoney.signedText(incoming) : nil
        let expense = outgoing > 0 ? LedgerMoney.signedText(-outgoing) : nil
        let plus = income.map { Text($0).foregroundStyle(isLoan ? HisobStyle.weekend : HisobStyle.green) }
        let minus = expense.map { Text($0).foregroundStyle(isLoan ? HisobStyle.weekend : HisobStyle.red) }
        let labels = [
            income.map { (isLoan ? "Olingan qarz " : "Kirim ") + $0 + " so‘m" },
            expense.map { (isLoan ? "Berilgan qarz " : "Chiqim ") + $0 + " so‘m" }
        ]
        return HStack(spacing: 8) {
            Text(title).foregroundStyle(HisobStyle.ink)
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    plus
                    if income != nil && expense != nil { Text("/").foregroundStyle(HisobStyle.secondaryInk) }
                    minus
                }
                VStack(alignment: .trailing, spacing: 3) {
                    plus
                    minus
                }
            }
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(labels.compactMap { $0 }.joined(separator: ", "))
        .accessibilityIdentifier(isLoan ? "hisob.dayLoanTotal.\(day)" : "hisob.dayTotal.\(day)")
    }
}

// Leave space beside the floating button only while a row scrolls past it.
private struct LedgerAddButtonClearance: ViewModifier {
    let buttonFrame: CGRect
    @State private var besideButton = false

    func body(content: Content) -> some View {
        content
            .padding(.trailing, besideButton ? buttonFrame.width : 0)
            .onGeometryChange(for: Bool.self) { row in
                row.frame(in: .global).intersects(buttonFrame)
            } action: { besideButton = $0 }
    }
}

struct LedgerEntryGroups: View {
    let entries: [LedgerEntry]
    let addButtonFrame: CGRect
    var onOpen: (LedgerEntry) -> Void

    var body: some View {
        // The overview limits rows, but its last day can have more transactions.
        let groups = Dictionary(grouping: entries.prefix(5), by: \.day)
        let fullDays = Dictionary(grouping: entries, by: \.day)
        VStack(alignment: .leading, spacing: 20) {
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                VStack(alignment: .leading, spacing: 4) {
                    let rows = groups[day] ?? []
                    LedgerDayHeader(day: day).padding(.bottom, 6)
                    VStack(spacing: 0) {
                        ForEach(rows) { entry in
                            if entry.id != rows.first?.id { Divider().padding(.leading, 40) }
                            Button { onOpen(entry) } label: { LedgerEntryRow(entry: entry) }.buttonStyle(.plain)
                                .modifier(LedgerAddButtonClearance(buttonFrame: addButtonFrame))
                        }
                        if let total = LedgerDayTotal(entries: fullDays[day] ?? []) {
                            Divider()
                            total.modifier(LedgerAddButtonClearance(buttonFrame: addButtonFrame))
                        }
                    }.padding(.horizontal, 12)
                        .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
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
                Text(message).font(.subheadline).foregroundStyle(HisobStyle.secondaryInk)
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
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
