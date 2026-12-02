import SwiftUI

struct VirdSettingsView: View {
    private enum ClockField { case start, end }

    @EnvironmentObject private var store: VirdStore
    @EnvironmentObject private var notifications: VirdNotifications
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft: VirdSettings
    @State private var paceText: String
    @FocusState private var enteringPace: Bool
    @State private var beforePrayer: Bool
    @State private var openClock: ClockField?
    @State private var warningPlan: VirdPlan?
    @State private var saveError: String?

    let plan: VirdPlan?
    let replacing: UUID?
    let onSaved: () -> Void

    init(plan: VirdPlan? = nil, replacing: UUID? = nil, onSaved: @escaping () -> Void) {
        self.plan = plan
        self.replacing = replacing
        self.onSaved = onSaved
        let settings = plan?.settings ?? VirdSettings()
        _draft = State(initialValue: settings)
        _paceText = State(initialValue: String(plan?.editablePagesPerDay ?? 2))
        _beforePrayer = State(initialValue: settings.start.offsetMinutes < 0)
    }

    var body: some View {
        if plan != nil {
            content.formHeader("Xatm rejasi")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        FormToolbarButton("Saqlash") { save() }
                            .bold().disabled(pagesPerDay == nil)
                            .accessibilityIdentifier("vird.save")
                    }
                }
        } else {
            content.menuHeader(replacing == nil ? "Xatm rejasi" : "Yangi xatm")
        }
    }

    private var content: some View {
        Group {
            if #available(iOS 17.0, *) {
                settingsForm
            } else {
                settingsForm
            }
        }
        .groupedPageSpacing()
        .scrollContentBackground(.hidden)
        .background(Palette.paper)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if plan == nil || enteringPace {
                bottomControls
            }
        }
        .tint(Palette.green)
        .environment(\.locale, Locale(identifier: "uz_Latn_UZ"))
        .environment(\.timeZone, ReminderCalendar.calendar.timeZone)
        .onChange(of: draft.start.timeKind) { _ in openClock = nil }
        .onChange(of: draft.notificationsEnabled) { _ in openClock = nil }
        .onChange(of: draft.hours) { hours in
            if hours == 0, openClock == .end { openClock = nil }
        }
        .alert("Hozirgi xatm o‘chirilsinmi?", isPresented: Binding(
            get: { warningPlan != nil },
            set: { if !$0 { warningPlan = nil } }
        ), presenting: warningPlan) { warned in
            Button("Bekor qilish", role: .cancel) {}
            Button("Natijani o‘chirib, yangidan boshlash", role: .destructive) {
                save(replacingConfirmed: warned)
            }
        } message: { warned in
            Text("Bu xatmda \(warned.completedPageCount) sahifa o‘qigansiz. Tasdiqlasangiz, hozirgi reja va o‘qish natijangiz o‘chadi. Ularni tiklab bo‘lmaydi. Yangi xatm 1-sahifadan boshlanadi.")
        }
        .alert("Rejani saqlab bo‘lmadi", isPresented: Binding(get: { saveError != nil }, set: {
            if !$0 { saveError = nil }
        })) {
            Button("Yopish") { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
    }

    private var bottomControls: some View {
        HStack {
            if enteringPace {
                Button { enteringPace = false } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .appIconTarget()
                }
                .accessibilityLabel("Klaviaturani yopish")
            }
            if plan == nil {
                startButton
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Palette.paper)
    }

    private var startButton: some View {
        Button {
            if let replacing {
                guard let current = store.plan, current.id == replacing else {
                    saveError = "Xatm rejasi o‘zgargan. Sozlamalarni qayta oching."
                    return
                }
                enteringPace = false
                warningPlan = current
            } else {
                save()
            }
        } label: {
            Text("Xatmni boshlash")
        }
        .buttonStyle(AppPrimaryButtonStyle())
        .disabled(pagesPerDay == nil)
        .accessibilityIdentifier("vird.save")
    }

    private var settingsForm: some View {
        Form {
            Section {
                let paceLayout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 8))
                paceLayout {
                    Text("Kunlik sahifalar")
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    HStack(spacing: 2) {
                        pageButton(increase: false)
                        TextField("Son", text: $paceText)
                            .focused($enteringPace).keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(Palette.ink)
                            .frame(width: typeSize.isAccessibilitySize ? 100 : 56)
                            .frame(minHeight: AppControl.minimumHeight)
                            .background(Palette.paper, in: RoundedRectangle(cornerRadius: AppRadius.control))
                            .overlay {
                                RoundedRectangle(cornerRadius: AppRadius.control)
                                    .strokeBorder(enteringPace ? Palette.green : Palette.mutedInk.opacity(0.35))
                                    .allowsHitTesting(false)
                            }
                            .accessibilityLabel("Kunlik sahifalar soni")
                            .accessibilityIdentifier("vird.pagesPerDay")
                        pageButton(increase: true)
                    }
                }.appInputRow()
                VStack(alignment: .leading, spacing: 4) {
                    Text(duration)
                        .font(.title2.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Palette.green)
                        .accessibilityIdentifier("vird.preview")
                    Text(paceSummary).font(.subheadline).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)
            }
            .listRowBackground(Palette.card)

            Section {
                Toggle("Vird uchun bildirishnoma", isOn: $draft.notificationsEnabled)
                    .accessibilityIdentifier("vird.notifications")
                if draft.notificationsEnabled {
                    Toggle(isOn: $draft.soundEnabled) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Bildirishnoma ovozi")
                            Text(draft.soundEnabled ? "iPhone’ning standart signali" : "Xabar ovozsiz keladi.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("vird.sound")
                }
            }
            .listRowBackground(Palette.card)

            if draft.notificationsEnabled {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Eslatma vaqti")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        if typeSize.isAccessibilitySize {
                            timeKindPicker.pickerStyle(.menu).labelsHidden()
                        } else {
                            timeKindPicker.pickerStyle(.segmented)
                        }
                    }
                    if draft.start.timeKind == .fixed {
                        clockRow(.start)
                    } else {
                        prayerRows
                    }
                    Picker("Qayta eslatish", selection: $draft.hours) {
                        Text("Kuniga bir marta").tag(0)
                        ForEach(Set([1, 2, 4, 6, 8, 12, 24, draft.hours]).sorted().filter { $0 > 0 }, id: \.self) { hours in
                            Text("Har \(hours) soatda").tag(hours)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("vird.interval")
                    if draft.hours > 0 { clockRow(.end) }
                } footer: {
                    notificationFooter
                }
                .listRowBackground(Palette.card)
            }
            if let plan {
                Section {
                    NavigationLink(value: plan.id) {
                        Text("Yangi xatm boshlash").foregroundStyle(.red)
                    }
                    .accessibilityIdentifier("vird.newPlan")
                } footer: {
                    Text("Yangi xatm hozirgi reja o‘rniga boshlanadi.")
                }
                .listRowBackground(Palette.card)
            }
        }
    }

    private var timeKindPicker: some View {
        Picker("Eslatma vaqti", selection: $draft.start.timeKind) {
            Text("Aniq vaqt").tag(ReminderTimeKind.fixed)
            Text("Namozga bog‘lash").tag(ReminderTimeKind.prayer)
        }
        .accessibilityIdentifier("vird.timeKind")
    }

    private var pagesPerDay: Int? {
        guard let count = Int(paceText), (1...VirdPlan.pageCount).contains(count) else { return nil }
        return count
    }

    private var currentPlan: VirdPlan? {
        guard let plan else { return nil }
        return store.plan.flatMap { $0.id == plan.id ? $0 : nil } ?? plan
    }

    private var duration: String {
        guard let pagesPerDay else { return "Sahifalar sonini kiriting" }
        if let currentPlan {
            return currentPlan.isComplete ? "Xatm tugallandi" : "\(currentPlan.remainingReadingDays(at: pagesPerDay)) kunda xatm qilasiz"
        }
        return "\(VirdPlan.daysToRead(VirdPlan.pageCount, at: pagesPerDay)) kunda xatm qilasiz"
    }

    private var paceSummary: String {
        guard let pagesPerDay else { return "1 dan 604 gacha sahifa sonini kiriting." }
        if let currentPlan {
            if currentPlan.isComplete { return "604 sahifa o‘qildi." }
            let remaining = VirdPlan.pageCount - currentPlan.completedPageCount
            if currentPlan.mode == .xatm && pagesPerDay == currentPlan.editablePagesPerDay {
                return "\(currentPlan.months) oylik jadval bo‘yicha \(remaining) sahifa qoldi."
            }
            if currentPlan.completedPageCount > 0 {
                return "\(remaining) sahifa qoldi · Kuniga \(pagesPerDay) sahifadan"
            }
        }
        return "\(VirdPlan.pageCount) sahifa · Kuniga \(pagesPerDay) sahifadan"
    }

    private func pageButton(increase: Bool) -> some View {
        let disabled = increase ? pagesPerDay == VirdPlan.pageCount : pagesPerDay == 1
        return Button {
            let count = pagesPerDay.map { $0 + (increase ? 1 : -1) } ?? 1
            paceText = String(count)
            enteringPace = false
        } label: {
            Image(systemName: increase ? "plus" : "minus")
                .font(.body.weight(.semibold))
                .appIconTarget()
                .foregroundStyle(disabled ? Palette.mutedInk : Palette.green)
                .background(Palette.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: AppRadius.control))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(increase ? "Bir sahifa qo‘shish" : "Bir sahifa kamaytirish")
        .accessibilityIdentifier(increase ? "vird.increment" : "vird.decrement")
    }

    @ViewBuilder private func clockRow(_ field: ClockField) -> some View {
        let isStart = field == .start
        let minute = isStart ? draft.start.hour * 60 + draft.start.minute : draft.endMinute
        Button { openClock = openClock == field ? nil : field } label: {
            LabeledContent(isStart ? "Birinchi eslatma" : "Shu vaqtgacha takrorlash") {
                Text(String(format: "%02d:%02d", minute / 60, minute % 60))
                    .monospacedDigit()
                    .foregroundStyle(openClock == field ? Palette.green : Palette.ink)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.quaternary, in: Capsule())
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(isStart ? "vird.start" : "vird.end")
        if openClock == field {
            HStack(spacing: 0) {
                timeWheel("Soat", count: 24, value: Binding(get: {
                    isStart ? draft.start.hour : draft.endMinute / 60
                }, set: { hour in
                    if isStart { draft.start.hour = hour } else { draft.endMinute = hour * 60 + draft.endMinute % 60 }
                }))
                Text(":").font(.title3.bold()).accessibilityHidden(true)
                timeWheel("Daqiqa", count: 60, value: Binding(get: {
                    isStart ? draft.start.minute : draft.endMinute % 60
                }, set: { part in
                    if isStart { draft.start.minute = part } else { draft.endMinute = draft.endMinute / 60 * 60 + part }
                }))
            }
        }
    }

    private func timeWheel(_ label: String, count: Int, value: Binding<Int>) -> some View {
        Picker(label, selection: value) {
            ForEach(0..<count, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .frame(maxWidth: .infinity)
        .frame(height: 145).clipped()
        .accessibilityLabel(label)
    }

    @ViewBuilder private var prayerRows: some View {
        Picker("Namoz", selection: $draft.start.prayer) {
            ForEach(Prayer.allCases.filter { $0 != .quyosh }) { prayer in
                Text(prayer.rawValue).tag(prayer.rawValue)
            }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("vird.prayer")
        Picker("Eslatish vaqti", selection: $beforePrayer) {
            Text("Oldin").tag(true)
            Text("Keyin").tag(false)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("vird.offsetDirection")
        .onChange(of: beforePrayer) { before in
            draft.start.offsetMinutes = abs(draft.start.offsetMinutes) * (before ? -1 : 1)
        }
        Stepper("\(abs(draft.start.offsetMinutes)) daqiqa", value: Binding(get: { abs(draft.start.offsetMinutes) }, set: {
            draft.start.offsetMinutes = $0 * (beforePrayer ? -1 : 1)
        }), in: 0...180, step: 5)
        .accessibilityIdentifier("vird.offset")
    }

    private var notificationFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            VirdSchedulePreview(settings: draft)
            if notifications.status == .denied {
                Text("Eslatma olish uchun iPhone sozlamalarida bildirishnomaga ruxsat bering.")
                Link("iPhone sozlamalarini ochish", destination: URL(string: UIApplication.openSettingsURLString)!)
            } else if notifications.status == .notDetermined {
                Button("Bildirishnomalarga ruxsat berish") {
                    Task { await notifications.requestPermission() }
                }
            } else if let plan, draft == plan.settings && pagesPerDay == plan.editablePagesPerDay {
                if let issue = notifications.issue { Text(issue) }
                if let date = notifications.scheduledThrough {
                    Text("Eslatmalar \(ReminderCalendar.dayAndMonth(date)) soat \(ReminderCalendar.time(date)) gacha belgilangan. Ilovani ochganda jadval yangilanadi.")
                }
            }
        }
    }

    private func save(replacingConfirmed warned: VirdPlan? = nil) {
        guard let pagesPerDay else { return }
        let saved: Bool
        if let plan {
            saved = store.updatePlan(id: plan.id, pagesPerDay: pagesPerDay, settings: draft)
        } else {
            guard store.plan == warned, replacing == warned?.id else {
                saveError = "Xatm rejasi o‘zgargan. Sozlamalarni qayta oching."
                return
            }
            saved = store.save(VirdPlan(pagesPerDay: pagesPerDay, settings: draft))
        }
        guard saved else {
            saveError = store.error ?? "Vird rejasini qayta ochib, yana urinib ko‘ring."
            return
        }
        if draft.notificationsEnabled && notifications.status == .notDetermined {
            let service = notifications
            Task { await service.requestPermission() }
        }
        onSaved()
    }
}

private struct VirdSchedulePreview: View {
    let settings: VirdSettings
    @AppStorage("namoz.region") private var regionID = "Toshkent"
    @AppStorage(PrayerPreferences.key) private var preferences = Data()
    @State private var month: PrayerMonth?
    @State private var loading = false

    var body: some View {
        TimelineView(.periodic(from: ReminderCalendar.start(Date()), by: 86400)) { context in
            let day = ReminderCalendar.start(context.date)
            Text(summary(on: day))
                .accessibilityIdentifier("vird.schedule.preview")
                .task(id: "\(settings.start.timeKind.rawValue)/\(regionID)/\(ReminderCalendar.key(day))") {
                    guard settings.start.timeKind == .prayer, let region else { return }
                    month = PrayerMonth.cached(slug: region.slug, date: day)
                    loading = month == nil
                    let updated = try? await PrayerMonth.load(slug: region.slug, date: day)
                    guard !Task.isCancelled else { return }
                    if let updated { month = updated }
                    loading = false
                }
        }
    }

    private var region: PrayerRegion? {
        PrayerGroup.catalog.lazy.flatMap(\.regions).first { $0.id == regionID }
    }

    private func summary(on day: Date) -> String {
        let times = VirdNotifications.windowTimes(settings: settings, on: day) { name, date in
            guard let prayer = Prayer(rawValue: name), let month, month.meta.region.slug == region?.slug,
                  let schedule = try? month.day(date) else { return nil }
            return schedule.instant(prayer, on: date, offset: PrayerPreferences(data: preferences)[prayer].offset)
        }
        guard !times.isEmpty else {
            let place = region?.name ?? regionID
            return loading ? "\(place) uchun namoz vaqti yuklanmoqda…" : "\(place) uchun bugungi namoz vaqti mavjud emas."
        }
        let byDay = Dictionary(grouping: times, by: ReminderCalendar.start)
        let groups = byDay.keys.sorted().map { date in
            let clocks = byDay[date, default: []].map(ReminderCalendar.time)
            let list = clocks.count > 1 ? clocks.dropLast().joined(separator: ", ") + " va " + clocks.last! : clocks[0]
            let prefix = date > day ? "ertasi kuni " : (date < day ? "avvalgi kuni " : "")
            return prefix + list
        }
        let prefix = settings.start.timeKind == .prayer ? "\(region?.name ?? regionID) uchun bugun " : ""
        return "Vird o‘qilmasa, " + prefix + groups.joined(separator: ", ") + " da xabar keladi."
    }
}
