import SwiftUI

struct ReminderEditorRoute: Identifiable {
    let id = UUID()
    var item: PersonalReminder?
}

struct ReminderListView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var prayers: ReminderPrayerTimes
    @EnvironmentObject private var notifications: ReminderNotifications
    @State private var browsingDate: Date?
    @State private var pickingDate = false
    @State private var editor: ReminderEditorRoute?
    @State private var selected: ReminderOccurrence?
    @State private var showSettings = false
    @State private var now = Date()
    @State private var schedule = ReminderDaySchedule(events: [], unresolved: [])
    @State private var isVisible = false

    private var refreshKey: ReminderListRefreshKey {
        .init(active: isVisible && phase == .active, browsingDate: browsingDate,
              items: store.state.items, prayerRevision: prayers.revision)
    }

    var body: some View {
        NavigationStack {
            content(now: now)
            .menuHeader(browsingDate == nil ? AppModule.eslatmalar.title : "", module: .eslatmalar)
            .toolbar {
                if browsingDate != nil {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button { browsingDate = nil } label: {
                            Label("Eslatmalar", systemImage: "chevron.left").labelStyle(.titleAndIcon)
                        }.accessibilityIdentifier("reminders.back")
                    }
                } else {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button { showSettings = true } label: { ModuleSettingsIcon(module: .eslatmalar) }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { editor = .init() } label: {
                    Label("Eslatma qo‘shish", systemImage: "plus")
                }.buttonStyle(AppPrimaryButtonStyle()).disabled(!store.isAvailable)
                    .accessibilityIdentifier("reminders.add")
                    .padding(.horizontal, AppSpacing.pageInset).padding(.vertical, 12).background(Palette.paper)
            }
            .sheet(item: $editor) { ReminderEditor(item: $0.item) }
            .sheet(item: $selected) { ReminderDetailView(occurrence: $0) }
            .sheet(isPresented: $showSettings) { ReminderSettingsView() }
            .sheet(isPresented: $pickingDate) {
                ReminderBrowseDatePicker(initial: browsingDate ?? Date()) { browsingDate = $0 }
            }
            .onChange(of: browsingDate) { prayers.browsingDay = $0 }
            .alert("Eslatmalar", isPresented: Binding(get: { store.error != nil && store.isAvailable }, set: { if !$0 { store.error = nil } })) {
                Button("Yopish", role: .cancel) { store.error = nil }
            } message: { Text(store.error ?? "") }
        }.tint(Palette.green)
            .onAppear { isVisible = true; prayers.browsingDay = browsingDate }
            .onDisappear { isVisible = false; prayers.browsingDay = nil }
            .task(id: refreshKey) {
                guard refreshKey.active else { return }
                var loadedDay: Date?
                while !Task.isCancelled {
                    let date = Date()
                    let day = ReminderCalendar.start(browsingDate ?? date)
                    if loadedDay != day {
                        schedule = ReminderSchedule.day(state: store.state, on: day, prayerTime: prayers.time)
                        loadedDay = day
                    }
                    now = date
                    let next = schedule.nextDisplayUpdate(after: date, showsCountdown: browsingDate == nil)
                    do {
                        try await Task.sleep(nanoseconds: UInt64(max(0.01, next.timeIntervalSinceNow) * 1_000_000_000))
                    } catch { return }
                }
            }
    }

    private func content(now: Date) -> some View {
        return VStack(spacing: 0) {
            // Kept outside the scrolling list, so day navigation is always available.
            if let browsingDate { browserHeader(date: browsingDate) }
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.sectionGap) {
                    if browsingDate == nil { todayHeader(now: now) }
                    notices
                    if schedule.events.isEmpty && schedule.unresolved.isEmpty && store.isAvailable {
                        VStack(spacing: 12) {
                            Image(systemName: "bell").font(.title).foregroundStyle(Palette.green)
                                .accessibilityHidden(true)
                            Text(browsingDate == nil ? "Bugun uchun eslatmalar yo‘q" : "Bu kun uchun eslatmalar yo‘q")
                                .font(.headline).multilineTextAlignment(.center).accessibilityIdentifier("reminders.empty")
                        }.frame(maxWidth: .infinity).padding(30)
                            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    }
                    if browsingDate == nil && !schedule.events.isEmpty {
                        section("Oldinda", events: schedule.upcoming(at: now), elapsed: false, now: now)
                        currentTimeDivider(now: now)
                        section("O‘tgan", events: schedule.elapsed(at: now), elapsed: true, now: now)
                    } else if !schedule.events.isEmpty {
                        rows(schedule.events, now: now)
                    }
                    if !schedule.unresolved.isEmpty { unresolvedSection }
                }.padding(AppSpacing.pageInset)
            }.id(browsingDate.map(ReminderCalendar.key) ?? "today")
        }.background(Palette.paper)
    }

    private func todayHeader(now: Date) -> some View {
        HStack(alignment: .top) {
            Text("Bugun, " + shortDate(now)).font(.subheadline.weight(.medium))
                .padding(.vertical, 8)
            Spacer()
            Button { browsingDate = ReminderCalendar.start(now) } label: {
                HStack(spacing: 5) { Text("Barchasi"); Image(systemName: "chevron.right").font(.caption.bold()) }
                    .padding(.vertical, 8)
            }.foregroundStyle(Palette.green).accessibilityIdentifier("reminders.browse")
                .accessibilityHint("Sana bo‘yicha eslatmalarni ko‘rish")
        }.foregroundStyle(Palette.ink)
    }

    private func browserHeader(date: Date) -> some View {
        HStack(spacing: 10) {
            dayArrow(-1, date: date)
            Button { pickingDate = true } label: {
                VStack(spacing: 5) {
                    HStack(spacing: 5) {
                        Text(dayTitle(date)).font(.headline).multilineTextAlignment(.center)
                        Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    }
                    Text(schedule.unresolved.isEmpty ? "\(schedule.events.count) ta eslatma" :
                            "\(schedule.events.count) ta belgilangan · \(schedule.unresolved.count) ta jadval kutmoqda")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("reminders.browse.date")
                .accessibilityHint("Sana tanlash kalendarini ochish")
            dayArrow(1, date: date)
        }.foregroundStyle(Palette.ink).padding(.horizontal, AppSpacing.pageInset).padding(.top, AppSpacing.pageInset)
    }

    private func dayArrow(_ offset: Int, date: Date) -> some View {
        Button { browsingDate = ReminderCalendar.adding(offset, to: date) } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .font(.headline).frame(width: AppControl.minimumHeight, height: AppControl.minimumHeight)
                .background(Palette.green.opacity(0.07), in: RoundedRectangle(cornerRadius: AppRadius.control))
        }.buttonStyle(.plain)
            .disabled(offset < 0 ? ReminderCalendar.key(date) <= "2000-01-01" : ReminderCalendar.key(date) >= "2100-12-31")
            .accessibilityIdentifier(offset < 0 ? "reminders.browse.previous" : "reminders.browse.next")
            .accessibilityLabel(offset < 0 ? "Oldingi kun" : "Keyingi kun")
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

    private func currentTimeDivider(now: Date) -> some View {
        HStack(spacing: 12) {
            Rectangle().frame(height: 1)
            Text("Hozir " + ReminderCalendar.time(now))
                .font(.subheadline.weight(.semibold)).monospacedDigit().fixedSize()
                .accessibilityIdentifier("reminders.now")
            Rectangle().frame(height: 1)
        }.foregroundStyle(Palette.green).padding(.vertical, 6)
            .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func section(_ title: String, events: [ReminderOccurrence], elapsed: Bool, now: Date) -> some View {
        if !events.isEmpty {
            VStack(alignment: .leading, spacing: AppSpacing.headingGap) {
                Text(title).font(.title3.bold()).foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(elapsed ? "reminders.elapsed" : "reminders.upcoming")
                VStack(spacing: AppSpacing.cardGap) {
                    ForEach(events) { event in
                        row(event, elapsed: elapsed,
                            countdown: !elapsed && event.id == events.first?.id ? timeRemaining(until: event.due, now: now) : nil)
                            .background(elapsed ? Palette.card : Palette.upcoming,
                                        in: RoundedRectangle(cornerRadius: AppRadius.card))
                    }
                }
            }
        }
    }

    private var unresolvedSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.headingGap) {
            Text("Namoz jadvali kutilmoqda").font(.headline).accessibilityAddTraits(.isHeader)
            VStack(spacing: AppSpacing.cardGap) {
                ForEach(schedule.unresolved) { item in
                    Button { editor = .init(item: item) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.title).font(.headline)
                                scheduleSummary(item)
                                Text(item.timingLabel).font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "pencil").font(.subheadline).foregroundStyle(Palette.green)
                        }.padding(16).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    }.buttonStyle(.plain).accessibilityHint("Eslatmani tahrirlash")
                        .accessibilityIdentifier("reminders.unresolved." + item.id.uuidString)
                }
            }
        }
    }

    private func rows(_ events: [ReminderOccurrence], now: Date) -> some View {
        VStack(spacing: 0) {
            ForEach(events) { event in
                row(event, elapsed: event.due <= now)
                    .background(event.due <= now ? Color.primary.opacity(0.045) : Color.clear)
                if event.id != events.last?.id { Divider().padding(.horizontal, 16) }
            }
        }.background(Palette.card).clipShape(RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private func row(_ event: ReminderOccurrence, elapsed: Bool, countdown: String? = nil) -> some View {
        Button { selected = event } label: {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 16))
            layout {
                Text(ReminderCalendar.time(event.due)).font(.title2.bold()).monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)
                if !dynamicTypeSize.isAccessibilitySize {
                    Rectangle().fill(elapsed ? Color.secondary.opacity(0.35) : Palette.green.opacity(0.2))
                        .frame(width: 1).padding(.vertical, 4)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(event.reminder.title).font(.headline).multilineTextAlignment(.leading)
                    scheduleSummary(event.reminder)
                    if event.reminder.timeKind == .prayer {
                        Text(event.reminder.timingLabel).font(.caption).foregroundStyle(.secondary)
                    }
                    if let countdown {
                        Text(countdown).font(.subheadline.weight(.medium))
                            .foregroundStyle(Palette.green).padding(.top, 3)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 64).padding(.horizontal, 16).padding(.vertical, 18)
                .foregroundStyle(elapsed ? Palette.mutedInk : Palette.ink)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("reminders.row." + event.reminder.id.uuidString)
            .accessibilityHint("Eslatma tafsilotlarini ko‘rish")
    }

    private func timeRemaining(until due: Date, now: Date) -> String {
        let seconds = due.timeIntervalSince(now)
        if seconds < 60 { return "Bir daqiqadan kam qoldi" }
        let minutes = Int(ceil(seconds / 60))
        if minutes < 60 { return "\(minutes) daqiqadan so‘ng" }
        let hours = minutes / 60, remainder = minutes % 60
        return remainder == 0 ? "\(hours) soatdan so‘ng" : "\(hours) soat \(remainder) daqiqadan so‘ng"
    }

    private func scheduleSummary(_ item: PersonalReminder) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(item.whenTitle()).font(.subheadline.weight(.medium)).lineLimit(1)
            Text(item.whenSubtitle()).font(.caption).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.tail)
        }
    }

    private func shortDate(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "uz_Latn_UZ")
        f.timeZone = ReminderCalendar.calendar.timeZone; f.dateFormat = "d-MMMM"
        return f.string(from: date)
    }
    private func dayTitle(_ date: Date) -> String {
        let weekdays = ["Yakshanba", "Dushanba", "Seshanba", "Chorshanba", "Payshanba", "Juma", "Shanba"]
        let year = ReminderCalendar.calendar.component(.year, from: date)
        let suffix = year == ReminderCalendar.calendar.component(.year, from: Date()) ? "" : " \(year)"
        return weekdays[ReminderCalendar.calendar.component(.weekday, from: date) - 1] + ", " + shortDate(date) + suffix
    }
    private func message(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.footnote).foregroundStyle(.secondary)
    }
}

private struct ReminderBrowseDatePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var draft: Date
    let onSelect: (Date) -> Void
    init(initial: Date, onSelect: @escaping (Date) -> Void) {
        _draft = State(initialValue: initial); self.onSelect = onSelect
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                ReminderMonthGrid(initial: draft, selected: [ReminderCalendar.key(draft)]) { key in
                    if let date = ReminderCalendar.date(key) { draft = date }
                }.padding(AppSpacing.pageInset)
            }.background(Palette.paper).menuHeader("Sana tanlash")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Bekor qilish") { dismiss() }.accessibilityIdentifier("reminders.browse.cancel")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Tanlash") { onSelect(draft); dismiss() }.fontWeight(.semibold)
                            .accessibilityIdentifier("reminders.browse.select")
                    }
                }
        }.tint(Palette.green)
            .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(470), .large])
            .presentationDragIndicator(.visible)
    }
}
