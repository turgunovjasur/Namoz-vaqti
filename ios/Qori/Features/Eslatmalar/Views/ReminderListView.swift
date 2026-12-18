import SwiftUI

enum ReminderDestination: Hashable {
    case search
    case list(UUID)
}

struct ReminderListView: View {
    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var prayers: ReminderPrayerTimes
    @EnvironmentObject private var notifications: ReminderNotifications
    @State private var browsingDate: Date?
    @State private var showingLists = false
    @State private var showSettings = false
    @State private var addingReminder = false
    @State private var creatingList: ReminderChecklist?
    @State private var selected: ReminderOccurrence?
    @State private var unresolved: PersonalReminder?
    @State private var path: [ReminderDestination] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                Picker("Ko‘rinish", selection: $showingLists) {
                    Text("Kalendar").tag(false)
                    Text("Ro‘yxatlar").tag(true)
                }.pickerStyle(.segmented).padding(.horizontal, AppSpacing.pageInset)
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.sectionGap) {
                        if showingLists {
                            if store.state.lists.isEmpty {
                                message("Hozircha ro‘yxatlar yo‘q", symbol: "checklist")
                            }
                            ForEach(store.state.lists) { list in
                                ChecklistLink(list: list, subtitle: list.progress)
                            }
                        } else {
                            TimelineView(.periodic(from: ReminderCalendar.start(Date()), by: 86400)) { _ in
                                calendarPage(day: browsingDate ?? Date())
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(AppSpacing.pageInset)
                }
            }
            .background(Palette.paper)
            .menuHeader("Eslatmalar", module: .eslatmalar)
            .toolbar {
                AppToolbarActions {
                    Button { path.append(.search) } label: {
                        Label("Qidiruv", systemImage: "magnifyingglass").labelStyle(.iconOnly).appIconTarget()
                    }
                    Button { showSettings = true } label: { ModuleSettingsIcon(module: .eslatmalar) }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    if showingLists { creatingList = ReminderChecklist() } else { addingReminder = true }
                } label: { Label(showingLists ? "Ro‘yxat yaratish" : "Eslatma qo‘shish", systemImage: "plus") }
                .buttonStyle(AppPrimaryButtonStyle()).disabled(!store.isAvailable)
                .accessibilityIdentifier(showingLists ? "reminders.createList" : "reminders.add")
                .padding(.horizontal, AppSpacing.pageInset).padding(.vertical, 12).background(Palette.paper)
            }
            .navigationDestination(for: ReminderDestination.self) { target in
                switch target {
                case .list(let id): ReminderChecklistView(id: id)
                case .search: ReminderSearchView()
                }
            }
            .sheet(isPresented: $addingReminder) { ReminderEditor(item: nil, day: browsingDate) }
            .sheet(item: $creatingList) { list in
                ReminderEditor(item: nil, checklist: list, creatingList: true) { path.append(.list(list.id)) }
            }
            .sheet(item: $selected) { ReminderDetailView(occurrence: $0) }
            .sheet(item: $unresolved) { ReminderEditor(item: $0) }
            .sheet(isPresented: $showSettings) { ReminderSettingsView() }
            .onAppear { prayers.browsingDay = browsingDate }
            .onChange(of: browsingDate) { prayers.browsingDay = $0 }
            .onDisappear { prayers.browsingDay = nil }
        }.tint(Palette.green)
    }

    private func calendarPage(day: Date) -> some View {
        let state = store.state
        let schedule = ReminderSchedule.day(state: state, on: day, prayerTime: prayers.time)
        return VStack(alignment: .leading, spacing: AppSpacing.sectionGap) {
            ReminderMonthCalendar(selected: ReminderCalendar.start(day), marked: { date in
                let events = ReminderSchedule.day(state: state, on: date, prayerTime: prayers.time)
                return !events.events.isEmpty || !events.unresolved.isEmpty
            }) { date in
                browsingDate = ReminderCalendar.calendar.isDateInToday(date) ? nil : date
            }
            Text(dayTitle(day)).font(.headline).foregroundStyle(Palette.ink)
                .accessibilityIdentifier("reminders.dayHeading")
            if schedule.events.isEmpty && schedule.unresolved.isEmpty && store.isAvailable {
                message("Bu kun uchun eslatmalar yo‘q", symbol: "bell")
                    .accessibilityIdentifier("reminders.empty")
            }
            VStack(spacing: 0) {
                ForEach(schedule.events) { event in
                    let list = state.checklist(event.reminder.id)
                    Button {
                        if let list { path.append(.list(list.id)) } else { selected = event }
                    } label: {
                        HStack(spacing: 12) {
                            Text(ReminderCalendar.time(event.due)).font(.headline).monospacedDigit()
                            Divider()
                            VStack(alignment: .leading, spacing: 3) {
                                Text(event.reminder.title).font(.headline)
                                Text(list?.progress ?? event.reminder.whenTitle()).font(.subheadline)
                                if list == nil {
                                    Text(event.reminder.whenSubtitle()).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.padding(14).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("reminders.row." + event.reminder.id.uuidString)
                    if event.id != schedule.events.last?.id { Divider().padding(.leading, 14) }
                }
            }.foregroundStyle(Palette.ink).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
            if !schedule.unresolved.isEmpty {
                Text("Namoz jadvali kutilmoqda").font(.headline)
                ForEach(schedule.unresolved) { item in
                    Button(item.title) {
                        if state.checklist(item.id) != nil { path.append(.list(item.id)) } else { unresolved = item }
                    }.accessibilityIdentifier("reminders.unresolved." + item.id.uuidString)
                }
            }
            notices
        }
    }

    private func dayTitle(_ date: Date) -> String {
        if ReminderCalendar.calendar.isDateInToday(date) { return "Bugun, " + ReminderCalendar.dayAndMonth(date) }
        let format = DateFormatter()
        format.locale = Locale(identifier: "uz_Latn_UZ")
        format.timeZone = ReminderCalendar.calendar.timeZone
        format.dateFormat = "EEEE, d-MMMM yyyy"
        let title = format.string(from: date)
        return title.prefix(1).uppercased() + title.dropFirst()
    }
    @ViewBuilder private var notices: some View {
        if !store.isAvailable { message(store.error ?? "Eslatmalarni ochib bo‘lmadi", symbol: "exclamationmark.triangle") }
        if store.state.notificationsEnabled, let issue = notifications.issue {
            VStack(alignment: .leading, spacing: 10) {
                message(issue, symbol: "bell.slash")
                Button("Bildirishnoma sozlamalari") { showSettings = true }.font(.subheadline.bold())
            }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        }
        if let issue = prayers.issue { message(issue, symbol: "wifi.slash") }
    }

    private func message(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.footnote).foregroundStyle(.secondary)
    }
}


/// Inline version of the day picker. Each date is a separate native button,
/// so the hit target and its accessibility label always refer to the same day.
private struct ReminderMonthCalendar: View {
    let selected: Date
    let marked: (Date) -> Bool
    let select: (Date) -> Void
    @State private var month: Date
    @State private var choosingMonth = false
    private let calendar = ReminderCalendar.calendar

    init(selected: Date, marked: @escaping (Date) -> Bool, select: @escaping (Date) -> Void) {
        self.selected = selected
        self.marked = marked
        self.select = select
        _month = State(initialValue: ReminderCalendar.calendar.dateInterval(of: .month, for: selected)!.start)
    }

    var body: some View {
        let offset = (calendar.component(.weekday, from: month) + 5) % 7
        let days = calendar.range(of: .day, in: .month, for: month)!.count
        VStack(spacing: 4) {
            HStack {
                monthArrow(-1)
                Spacer()
                Button { choosingMonth = true } label: {
                    Text(monthTitle).font(.headline)
                }
                Spacer()
                monthArrow(1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(ReminderCalendar.weekdays, id: \.0) { _, label in
                    Text(label).font(.caption).foregroundStyle(Palette.mutedInk)
                }
                ForEach(0..<(offset + days), id: \.self) { position in
                    if position < offset {
                        Color.clear.frame(height: AppControl.minimumHeight).accessibilityHidden(true)
                    } else {
                        dayCell(ReminderCalendar.adding(position - offset, to: month))
                    }
                }
            }
        }
        .padding(8).foregroundStyle(Palette.ink)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        .onChange(of: selected) { day in
            month = calendar.dateInterval(of: .month, for: day)!.start
        }
        .sheet(isPresented: $choosingMonth) {
            AppDayPicker(title: "Sana tanlash", date: selected, calendar: calendar,
                         minimum: ReminderCalendar.selectableDays.lowerBound,
                         maximum: ReminderCalendar.selectableDays.upperBound, marked: marked) { day in
                month = calendar.dateInterval(of: .month, for: day)!.start
                select(day)
            }
        }
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "uz_Latn_UZ")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: month).capitalized
    }

    private func monthArrow(_ step: Int) -> some View {
        let target = calendar.date(byAdding: .month, value: step, to: month)!
        return Button { month = target } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right").appIconTarget()
        }.foregroundStyle(Palette.green)
            .disabled(!ReminderCalendar.selectableDays.contains(target))
            .accessibilityLabel(step < 0 ? "Oldingi oy" : "Keyingi oy")
            .accessibilityIdentifier(step < 0 ? "reminders.previousMonth" : "reminders.nextMonth")
    }

    private func dayCell(_ day: Date) -> some View {
        let selectedDay = calendar.isDate(day, inSameDayAs: selected)
        let hasEvents = marked(day)
        return Button { select(day) } label: {
            ZStack(alignment: .bottom) {
                Text(String(calendar.component(.day, from: day)))
                    .font(.body.weight(selectedDay ? .semibold : .regular))
                    .foregroundStyle(selectedDay ? Color.white : Palette.ink)
                    .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                    .background(selectedDay ? Palette.buttonGreen : .clear,
                                in: RoundedRectangle(cornerRadius: AppRadius.control))
                if hasEvents {
                    Circle().fill(selectedDay ? Color.white : Palette.green).frame(width: 5, height: 5)
                        .padding(.bottom, 3)
                }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(ReminderCalendar.fullDateLabel(day))
            .accessibilityValue(hasEvents ? "Eslatma bor" : "")
            .accessibilityAddTraits(selectedDay ? .isSelected : [])
            .accessibilityIdentifier("reminders.day." + ReminderCalendar.key(day))
    }
}
