import SwiftUI

private func virdPages(_ pages: ClosedRange<Int>) -> String {
    if pages.count == 1 { return "\(pages.lowerBound)-sahifa" }
    return "\(pages.lowerBound)–\(pages.upperBound)-sahifalar"
}

private func verseCaption(_ pages: ClosedRange<Int>, in library: [Surah], namingSurah: Bool = false) -> String {
    guard let firstSurah = library.first(where: { ($0.verses.last?.tajwid.page ?? 0) >= pages.lowerBound }),
          let first = firstSurah.verses.first(where: { $0.tajwid.page == pages.lowerBound }),
          let lastSurah = library.last(where: { ($0.verses.first?.tajwid.page ?? Int.max) <= pages.upperBound }),
          let last = lastSurah.verses.last(where: { $0.tajwid.page == pages.upperBound }) else { return "" }

    if firstSurah.id == lastSurah.id {
        let name = namingSurah ? "\(firstSurah.name) surasi," : firstSurah.name
        return "\(name) \(verseNumbers(first.id, last.id))"
    }
    if namingSurah, lastSurah.id == firstSurah.id + 1,
       let boundaryEnd = firstSurah.verses.last, let boundaryStart = lastSurah.verses.first {
        let start = verseNumbers(first.id, boundaryEnd.id)
        let end = verseNumbers(boundaryStart.id, last.id)
        return "\(firstSurah.name), \(start) · \(lastSurah.name), \(end)"
    }
    return "\(firstSurah.name) \(first.id)-oyatidan \(lastSurah.name) \(last.id)-oyatigacha"
}

private func verseNumbers(_ first: Int, _ last: Int) -> String {
    first == last ? "\(first)-oyat" : "\(first)–\(last)-oyatlar"
}

struct VirdView: View {
    let library: [Surah]
    @EnvironmentObject private var store: VirdStore
    @State private var editingSettings = false
    @State private var selectedDay: Date?

    var body: some View {
        Group {
            if let plan = store.plan {
                TimelineView(.periodic(from: ReminderCalendar.start(Date()), by: 24 * 3600)) { context in
                    dashboard(plan, day: context.date)
                }
                .menuHeader("Xatm rejasi")
                .sheet(isPresented: $editingSettings) {
                    NavigationStack {
                        VirdSettingsView(plan: plan) { editingSettings = false }
                        .navigationDestination(for: UUID.self) { planID in
                            VirdSettingsView(replacing: planID) { editingSettings = false }
                        }
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                FormToolbarButton("Yopish") { editingSettings = false }
                            }
                        }
                    }
                    .tint(Palette.green)
                }
            } else {
                VirdSettingsView {}
            }
        }
        .toolbar {
            if store.plan != nil {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { selectedDay = nil; editingSettings = true } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Reja sozlamalari")
                    .accessibilityIdentifier("vird.settings")
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }

    private func dashboard(_ plan: VirdPlan, day: Date) -> some View {
        let today = plan.assignment(on: day)
        let readCount = plan.pagesRead(on: day)
        let shortfall = plan.dailyShortfall(on: day)
        let backlog = plan.overdueAssignments(on: day)
        let pending = backlog.filter { $0.pages != today }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                if let today, plan.mode == .daily {
                    VStack(spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "book").font(.subheadline)
                                .foregroundStyle(Palette.green).accessibilityHidden(true)
                            Text("To‘xtagan joyingiz").font(.system(.headline, design: .serif))
                        }
                        Text(virdPages(today))
                            .font(.system(.largeTitle, design: .serif, weight: .bold))
                        Text("Reja: kuniga \(plan.pagesPerDay) sahifa")
                            .font(.subheadline).foregroundStyle(Palette.ink.opacity(0.78))
                        if shortfall.pages == 0 {
                            Text(verseCaption(today, in: library)).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if readCount > 0 {
                            Text("Bugun \(readCount)/\(plan.pagesPerDay) sahifa o‘qildi")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.green)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(Palette.upcoming, in: RoundedRectangle(cornerRadius: AppRadius.card))
                } else if let today {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(backlog.first?.pages == today ? "Qolgan vird" : "Bugungi vird")
                            .foregroundStyle(.secondary)
                        Text(virdPages(today)).font(.largeTitle.bold())
                        Text(verseCaption(today, in: library)).foregroundStyle(Palette.ink)
                    }
                } else if plan.isComplete || plan.finished(on: day) != nil {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.circle").font(.system(size: 54, weight: .light))
                            .foregroundStyle(Palette.green).accessibilityHidden(true)
                        Text(plan.isComplete ? "Xatm tugallandi" : "Bugungi vird o‘qildi")
                            .font(.title2.bold()).accessibilityIdentifier("vird.today.complete")
                        if let read = plan.finished(on: day), read.count == readCount || plan.mode == .xatm {
                            Text(virdPages(read))
                            Text(verseCaption(read, in: library)).foregroundStyle(.secondary)
                        } else if readCount > 0 {
                            Text("Bugun \(readCount) sahifa o‘qildi")
                        }
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    if let next = plan.assignment(on: ReminderCalendar.adding(1, to: day)) {
                        VStack(alignment: .leading, spacing: 6) {
                            LabeledContent("Ertaga", value: virdPages(next))
                            Text(verseCaption(next, in: library)).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .padding().background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    }
                }

                if shortfall.pages > 0 {
                    VirdShortfallRow(days: shortfall.days, pages: shortfall.pages)
                }
                if !pending.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Avvalgi kunlardan").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                        LazyVStack(alignment: .leading, spacing: 0) {
                            Text("\(pending.reduce(0) { $0 + $1.pages.count }) sahifa qolgan")
                                .font(.headline).padding(.vertical, 14)
                            ForEach(pending.reversed(), id: \.date) { entry in
                                Divider()
                                NavigationLink {
                                    VirdReaderView(library: library, pages: entry.pages, planID: plan.id)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(ReminderCalendar.calendar.isDate(entry.date, inSameDayAs: ReminderCalendar.adding(-1, to: day))
                                                 ? "Kecha" : ReminderCalendar.dayAndMonth(entry.date))
                                                .font(.subheadline).foregroundStyle(.secondary)
                                            Text(virdPages(entry.pages))
                                            Text(verseCaption(entry.pages, in: library)).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 12).frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("vird.overdue.\(entry.pages.lowerBound)")
                            }
                        }
                        .padding(.horizontal, 16)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    }
                }
                if plan.mode == .daily && !plan.isComplete {
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent("O‘qilgan sahifalar", value: "\(plan.completedPageCount) / \(VirdPlan.pageCount)")
                            .font(.subheadline.weight(.semibold))
                        ProgressView(value: Double(plan.completedPageCount), total: Double(VirdPlan.pageCount))
                            .tint(Palette.green).accessibilityHidden(true)
                        let finish = plan.estimatedFinish(on: day)
                        Text("Taxminiy tugash · \(ReminderCalendar.dayAndMonth(finish)) \(String(ReminderCalendar.calendar.component(.year, from: finish)))")
                            .font(.subheadline).foregroundStyle(Palette.ink.opacity(0.76))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("vird.progress")
                }
                VirdActivityCalendar(plan: plan, day: day, library: library, selectedDay: $selectedDay)
            }
            .padding(AppSpacing.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .onTapGesture { selectedDay = nil }
        .onDisappear { selectedDay = nil }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let today {
                readingButton(today, planID: plan.id,
                              title: plan.mode == .daily && readCount > 0 ? "Davom etish" : "O‘qishni boshlash",
                              identifier: "vird.today")
            } else if let page = plan.additionalPage(on: day) {
                readingButton(page...page, planID: plan.id, title: "O‘qishni davom ettirish", identifier: "vird.extra")
            }
        }
        .foregroundStyle(Palette.ink).background(Palette.paper)
    }

    private func readingButton(_ pages: ClosedRange<Int>, planID: UUID, title: String, identifier: String) -> some View {
        NavigationLink {
            VirdReaderView(library: library, pages: pages, planID: planID)
        } label: {
            Text(title)
        }
        .buttonStyle(AppPrimaryButtonStyle())
        .accessibilityIdentifier(identifier)
        .padding(.horizontal, 16).padding(.vertical, 6)
        .background(Palette.paper)
    }
}

private struct VirdShortfallRow: View {
    let days: Int
    let pages: Int
    private let ink = Palette.adaptive(UIColor(red: 0.44, green: 0.29, blue: 0.04, alpha: 1),
                                       UIColor(red: 1, green: 0.82, blue: 0.46, alpha: 1))
    private let fill = Palette.adaptive(UIColor(red: 1, green: 0.95, blue: 0.80, alpha: 1),
                                        UIColor(red: 0.23, green: 0.18, blue: 0.09, alpha: 1))

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                heading
                Spacer(minLength: 6)
                values.fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) { heading; values }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill, in: RoundedRectangle(cornerRadius: AppRadius.card))
        .overlay { RoundedRectangle(cornerRadius: AppRadius.card).strokeBorder(ink.opacity(0.18)) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("vird.shortfall")
    }

    private var heading: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle").font(.body.weight(.medium))
                .frame(width: 28, height: 28)
                .background(ink.opacity(0.08), in: Circle()).accessibilityHidden(true)
            Text("Rejadan ortda qolish").font(.subheadline)
        }
    }

    private var values: some View {
        HStack(spacing: 10) {
            Text("\(days) kun")
            Rectangle().fill(.secondary.opacity(0.25)).frame(width: 1, height: 20).accessibilityHidden(true)
            Text("\(pages) sahifa")
        }
        .font(.headline)
    }
}

private struct VirdActivityCalendar: View {
    let plan: VirdPlan
    let day: Date
    let library: [Surah]
    @Binding var selectedDay: Date?
    @State private var selectedMonth: Date?
    @ScaledMetric(relativeTo: .body) private var cellHeight: CGFloat = 38

    private static let monthTitle: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "uz_Latn_UZ")
        formatter.calendar = ReminderCalendar.calendar
        formatter.timeZone = ReminderCalendar.calendar.timeZone
        formatter.dateFormat = "LLLL yyyy"
        return formatter
    }()

    var body: some View {
        let calendar = ReminderCalendar.calendar
        let currentMonth = calendar.dateInterval(of: .month, for: day)!.start
        let first = min(selectedMonth ?? currentMonth, currentMonth)
        let offset = (calendar.component(.weekday, from: first) + 5) % 7
        let counts = plan.dailyPageCounts(inMonthOf: first)
        let slots = ((offset + counts.count + 6) / 7) * 7
        VStack(alignment: .leading, spacing: 10) {
            let title = Text("Oylik faollik").font(.title3.bold())
            let navigation = HStack(spacing: 0) {
                monthButton(previous: true, from: first, current: currentMonth)
                Text(Self.monthTitle.string(from: first).capitalized)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("vird.month.title")
                monthButton(previous: false, from: first, current: currentMonth)
            }
            ViewThatFits(in: .horizontal) {
                HStack {
                    title.fixedSize()
                    Spacer(minLength: 4)
                    navigation.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    title
                    navigation
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 4), count: 7), spacing: 4) {
                ForEach(ReminderCalendar.weekdays, id: \.0) { weekday in
                    Text(weekday.1).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        .padding(.bottom, 3).accessibilityHidden(true)
                }
                ForEach(0..<slots, id: \.self) { slot in
                    let index = slot - offset
                    if counts.indices.contains(index) {
                        let date = ReminderCalendar.adding(index, to: first)
                        Button {
                            selectedDay = selectedDay == date ? nil : date
                        } label: {
                            cell(number: index + 1, pages: counts[index], isToday: calendar.isDate(date, inSameDayAs: day))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selectedDay == date ? .isSelected : [])
                        .accessibilityIdentifier("vird.month.day.\(index + 1)")
                        .anchorPreference(key: SelectedDayBounds.self, value: .bounds) {
                            selectedDay == date ? $0 : nil
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 6).fill(.secondary.opacity(0.10))
                            .frame(height: cellHeight).accessibilityHidden(true)
                    }
                }
            }
            Text("\(counts.filter { $0 > 0 }.count) kun o‘qildi · \(counts.reduce(0, +)) sahifa")
                .font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("vird.month.summary")
        }
        .padding(12)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        .overlay { RoundedRectangle(cornerRadius: AppRadius.card).strokeBorder(.primary.opacity(0.1)) }
        .overlayPreferenceValue(SelectedDayBounds.self) { anchor in
            if let selectedDay, let anchor {
                GeometryReader { geometry in
                    let rect = geometry[anchor]
                    Color.clear.overlay(alignment: .topLeading) {
                        detail(on: selectedDay)
                            .padding(.horizontal, 6)
                            .alignmentGuide(.leading) { size in
                                -max(0, min(rect.midX - size.width / 2, geometry.size.width - size.width))
                            }
                            .alignmentGuide(.top) { $0.height - rect.minY + 3 }
                    }
                }
                .allowsHitTesting(false)
            }
        }
    }

    private func monthButton(previous: Bool, from month: Date, current: Date) -> some View {
        Button {
            guard let target = ReminderCalendar.calendar.date(byAdding: .month, value: previous ? -1 : 1, to: month) else { return }
            selectedDay = nil
            selectedMonth = target < current ? target : nil
        } label: {
            Image(systemName: previous ? "chevron.left" : "chevron.right")
                .font(.subheadline.weight(.semibold))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .disabled(!previous && month == current)
        .accessibilityLabel(previous ? "Oldingi oy" : "Keyingi oy")
    }

    private func detail(on date: Date) -> some View {
        let ranges = plan.readRanges(on: date)
        let captions = ranges.map { verseCaption($0, in: library, namingSurah: true) }.filter { !$0.isEmpty }
        return VStack(spacing: 3) {
            if ranges.isEmpty {
                Text("Sahifa o‘qilmagan")
            } else {
                if !captions.isEmpty { Text(captions.joined(separator: " · ")).bold() }
                Text(ranges.map(virdPages).joined(separator: " · ")).font(.footnote)
            }
        }
        .font(.subheadline).multilineTextAlignment(.center)
        .foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color(red: 0.125, green: 0.235, blue: 0.196), in: RoundedRectangle(cornerRadius: 9))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("vird.month.detail")
    }

    private func cell(number: Int, pages: Int, isToday: Bool) -> some View {
        let filled = pages >= 2
        let tint = filled ? Palette.buttonGreen : (pages > 0 ? Palette.green.opacity(0.22) : Color.secondary.opacity(0.10))
        let shape = RoundedRectangle(cornerRadius: 6)
        return Text(verbatim: String(number))
            .font(.body.weight(pages > 0 || isToday ? .semibold : .regular))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
            .frame(maxWidth: .infinity, minHeight: cellHeight)
            .foregroundStyle(filled ? .white : Palette.ink)
            .background(tint, in: shape)
            .overlay {
                if isToday {
                    shape.strokeBorder(filled ? Color.white : Palette.green, lineWidth: 1.5)
                    shape.strokeBorder(Palette.green, lineWidth: 0.6)
                }
            }
            .accessibilityLabel("\(isToday ? "Bugun, " : "")\(number)-kun, \(pages) sahifa")
    }
}

private struct SelectedDayBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        if let next = nextValue() { value = next }
    }
}

struct VirdReaderView: View {
    let library: [Surah]
    let pages: ClosedRange<Int>
    let planID: UUID
    @EnvironmentObject private var store: VirdStore
    @Environment(\.dismiss) private var dismiss
    @State private var page: Int
    @State private var completionFailed = false
    private var preferences = ReadingPreferences()

    init(library: [Surah], pages: ClosedRange<Int>, planID: UUID) {
        self.library = library
        self.pages = pages
        self.planID = planID
        _page = State(initialValue: pages.lowerBound)
    }

    private var sections: [Surah] {
        library.compactMap { surah in
            guard let first = surah.verses.first, let last = surah.verses.last,
                  first.tajwid.page <= page, page <= last.tajwid.page else { return nil }
            return Surah(id: surah.id, name: surah.name, verses: surah.verses.filter { $0.tajwid.page == page })
        }
    }

    var body: some View {
        let chapters = sections
        let immersive = preferences.layout == .mushaf && !chapters.isEmpty
        VStack(spacing: 0) {
            if chapters.isEmpty {
                Text("Bu sahifadagi oyatlarni ochib bo‘lmadi.").frame(maxHeight: .infinity)
            } else {
                ReaderView(page: page, chapters: chapters, onComplete: completePage)
                    .id(page)
            }
            if !immersive { VirdPageConfirmation(action: completePage).disabled(chapters.isEmpty) }
        }
        .background {
            Palette.paper.ignoresSafeArea()
            preferences.page.surface.ignoresSafeArea(edges: immersive ? .all : [.horizontal, .bottom])
        }
        .statusBarHidden(immersive)
        .toolbar(chapters.isEmpty ? .visible : .hidden, for: .navigationBar)
        .menuHeader("\(page)-sahifa")
        .toolbar(.hidden, for: .tabBar)
        .alert("Virdni belgilab bo‘lmadi", isPresented: $completionFailed) {
            Button("Yopish") {}
        } message: {
            Text(store.error ?? "Rejadagi sahifalarni qayta tekshiring.")
        }
    }

    private func completePage() {
        let lastPage = pages.upperBound
        guard store.completePage(page, planID: planID) else {
            completionFailed = true
            return
        }
        if page < lastPage { page += 1 } else { dismiss() }
    }
}

struct VirdPageConfirmation: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("O‘qidim", systemImage: "checkmark")
        }
        .buttonStyle(AppPrimaryButtonStyle())
        .accessibilityHint("Faqat shu sahifani o‘qilgan deb belgilaydi.")
        .accessibilityIdentifier("vird.complete")
        .padding(.horizontal).padding(.vertical, 6)
    }

}
