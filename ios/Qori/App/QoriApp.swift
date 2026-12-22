import SwiftUI
import WidgetKit

@main
struct QoriApp: App {
    @StateObject private var menus: MenuStore
    @StateObject private var alerts: PrayerAlerts
    @StateObject private var nasihat: NasihatStore
    @StateObject private var adviceAlerts = AdviceNotifications()
    @StateObject private var loanAlerts = LedgerLoanAlerts()
    @StateObject private var ledger = LedgerStore.shared
    @StateObject private var reminders = ReminderStore()
    @StateObject private var reminderPrayers = ReminderPrayerTimes()
    @StateObject private var reminderNotifications = ReminderNotifications()
    @StateObject private var vird = VirdStore()
    @StateObject private var virdNotifications = VirdNotifications()
    @State private var reminderPlan: ReminderSchedule.Plan?
    @State private var openedReminder: ReminderOccurrence?
    @State private var clockRevision = 0
    @Environment(\.scenePhase) private var phase
    @AppStorage(LedgerVoicePreference.key) private var voiceEnabled = false
    @AppStorage(LedgerVoicePreference.modeKey) private var voiceMode: LedgerVoiceMode = .automatic
    @AppStorage(AppAppearance.key) private var appearance = AppAppearance.system.rawValue
    @AppStorage("namoz.region") private var regionID = "Toshkent"
    @AppStorage(PrayerPreferences.key) private var preferences = Data()

    init() {
        let delegate = PrayerAlerts()
        _alerts = StateObject(wrappedValue: delegate)
        #if DEBUG && targetEnvironment(simulator)
        let environment = ProcessInfo.processInfo.environment
        if let session = environment["VIRD_UI_TEST_SESSION"].flatMap(UUID.init(uuidString:)) {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(session.uuidString)
            let isolated = VirdStore(directory: directory)
            if isolated.plan == nil, environment["VIRD_UI_TEST_BACKLOG"] == "1" {
                let start = ReminderCalendar.adding(-2, to: Date())
                var plan = VirdPlan(mode: .xatm, months: 12, started: start)
                plan.settings.notificationsEnabled = false
                isolated.save(plan)
            } else if isolated.plan == nil, environment["VIRD_UI_TEST_BACKLOG"] == "daily" {
                let start = ReminderCalendar.adding(-9, to: Date())
                var plan = VirdPlan(pagesPerDay: 2, started: start)
                plan.settings.notificationsEnabled = false
                for offset in 0..<4 {
                    let day = ReminderCalendar.adding(offset, to: start)
                    if let pages = plan.assignment(on: day) { plan.complete(pages, on: day) }
                }
                isolated.save(plan)
            }
            _vird = StateObject(wrappedValue: isolated)
        }
        #endif
        let store = MenuStore()
        _menus = StateObject(wrappedValue: store)
        _nasihat = StateObject(wrappedValue: NasihatStore(enabled: store.preferences.contains(.nasihat),
                                                         disabledAt: store.preferences.disabledAt[.nasihat]))
    }
    var body: some Scene {
        WindowGroup {
            #if DEBUG && targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-previewOpenLoans") {
                HisobHistoryPreview(sampleLoans: true).environmentObject(menus).environmentObject(loanAlerts)
            } else if ProcessInfo.processInfo.arguments.contains("-previewHisobHistory") {
                HisobHistoryPreview()
            } else {
                appContent
            }
            #else
            appContent
            #endif
        }
    }

    private var appContent: some View {
            Group {
                if menus.preferences.enabled.count == 1 {
                    screen(menus.preferences.enabled[0])
                } else {
                    TabView(selection: $menus.selected) {
                        ForEach(menus.preferences.enabled) { module in
                            screen(module).tabItem { Label(module.title, systemImage: module.icon) }.tag(module)
                        }
                    }
                }
            }
            .tint(Palette.green)
            .preferredColorScheme((AppAppearance(rawValue: appearance) ?? .system).colorScheme)
            .sheet(isPresented: $menus.showingSettings) { AppSettingsView(initial: menus.preferences) }
            .environmentObject(menus).environmentObject(alerts)
            .environmentObject(nasihat).environmentObject(adviceAlerts).environmentObject(ledger).environmentObject(loanAlerts)
            .environmentObject(LedgerVoiceProcessor.shared)
            .environmentObject(reminders).environmentObject(reminderPrayers).environmentObject(reminderNotifications)
            .environmentObject(vird).environmentObject(virdNotifications)
            .sheet(item: $openedReminder) { event in
                Group {
                    if reminders.state.checklist(event.reminder.id) != nil {
                        NavigationStack {
                            ReminderChecklistView(id: event.reminder.id)
                                .toolbar { SheetCloseAction { openedReminder = nil } }
                        }
                    } else {
                        ReminderDetailView(occurrence: event)
                    }
                }.environmentObject(reminders).environmentObject(reminderPrayers)
                    .environmentObject(reminderNotifications)
            }
            .environment(\.defaultMinListRowHeight, AppControl.minimumHeight)
            .onAppear { applyModules() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                clockRevision += 1
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                clockRevision += 1
            }
            .onChange(of: ledger.voiceDrafts.map(\.id)) { _ in
                if #available(iOS 18, *) { LedgerVoiceRecorder.shared.refreshWidget() }
            }
            .onChange(of: ledger.state.entries) { _ in
                loanAlerts.refresh(store: ledger, enabled: menus.preferences.contains(.hisob), askPermission: true,
                                   limit: budget.loans)
            }
            .task(id: "\(phase == .active)/\(menus.preferences.contains(.hisob))/\(budget.loans)/\(clockRevision)") {
                if phase == .active { loanAlerts.refresh(store: ledger, enabled: menus.preferences.contains(.hisob), limit: budget.loans) }
            }
            .task(id: "\(phase == .active)/\(voiceEnabled)/\(voiceMode.rawValue)/\(menus.preferences.contains(.hisob))") {
                if !voiceEnabled || !menus.preferences.contains(.hisob) {
                    LedgerVoiceProcessor.shared.cancelAll()
                } else if voiceMode == .recordOnly {
                    LedgerVoiceProcessor.shared.cancelAutomatic()
                } else if phase == .active {
                    LedgerVoiceProcessor.shared.resumeAutomaticDrafts()
                }
                publishDashboard()
            }
            .onChange(of: menus.preferences) { _ in applyModules(); publishDashboard() }
            .onReceive(alerts.$nasihatNotificationID) { id in
                guard let id, menus.preferences.contains(.nasihat) else { return }
                menus.selected = .nasihat
                nasihat.openNotification(id: id)
            }
            .onChange(of: reminderNotifications.status) { _ in
                if let reminderPlan { applyNotifications(reminderPlan) }
            }
            .onReceive(alerts.$virdResponse.receive(on: RunLoop.main)) { response in
                guard let response else { return }
                if menus.preferences.contains(.qori) {
                    menus.showingSettings = false
                    openedReminder = nil
                    menus.selected = .qori
                    virdNotifications.open(response, plan: vird.plan)
                }
                alerts.virdResponse = nil
            }
            .onReceive(alerts.$reminderResponse) { response in
                guard let response, menus.preferences.contains(.eslatmalar),
                      let item = reminders.state.items.first(where: { $0.id == response.reminderID }),
                      let day = ReminderCalendar.date(response.day) else { return }
                menus.selected = .eslatmalar
                let event = ReminderOccurrence(reminder: item, day: day, due: response.due)
                openedReminder = event
                alerts.reminderResponse = nil
            }
            .task(id: reminderTaskKey) {
                let items = prayerItems
                guard phase == .active, menus.preferences.contains(.eslatmalar) || !items.isEmpty else { return }
                let region = PrayerGroup.catalog.lazy.flatMap(\.regions).first { $0.id == regionID }
                while !Task.isCancelled {
                    await reminderPrayers.refresh(region: region, data: preferences, items: items)
                    guard !Task.isCancelled, items.contains(where: { $0.timeKind == .prayer }) else { return }
                    let now = Date()
                    let next = ReminderSchedule.nextMaintenance(after: now, events: [], hasPrayerReminders: true,
                                                                missingPrayerTimes: reminderPrayers.issue != nil)
                    do { try await Task.sleep(nanoseconds: UInt64(max(0.01, next.timeIntervalSinceNow) * 1_000_000_000)) }
                    catch { return }
                }
            }
            .task(id: virdTaskKey) {
                guard phase == .active else { return }
                while !Task.isCancelled {
                    let plan = activeVird
                    let isPrayer = plan?.settings.start.timeKind == .prayer
                    let times = reminderPrayers.snapshot(region: regionID, settings: preferences)
                    await virdNotifications.refresh(plan: plan, limit: budget.vird, prayerTime: times.time,
                                                   prayerIssue: isPrayer ? reminderPrayers.issue : nil)
                    guard !Task.isCancelled, plan != nil else { return }
                    let midnight = ReminderCalendar.adding(1, to: ReminderCalendar.start(Date()))
                    let next = min(midnight, virdNotifications.scheduledThrough?.addingTimeInterval(1) ?? midnight)
                    do { try await Task.sleep(nanoseconds: UInt64(max(0.1, next.timeIntervalSinceNow) * 1_000_000_000)) }
                    catch { return }
                }
            }
            .task(id: planKey) {
                guard phase == .active else { return }
                guard menus.preferences.contains(.eslatmalar), reminders.isAvailable else {
                    installReminderPlan(.init())
                    return
                }
                let state = reminders.state
                let times = reminderPrayers.snapshot(region: regionID, settings: preferences)
                while !Task.isCancelled {
                    let now = Date()
                    let plan = await times.plan(for: state, at: now)
                    guard !Task.isCancelled else { return }
                    installReminderPlan(plan)
                    let next = ReminderSchedule.nextMaintenance(after: now, events: plan.notifications,
                                                                hasPrayerReminders: false, missingPrayerTimes: false)
                    do { try await Task.sleep(nanoseconds: UInt64(max(0.01, next.timeIntervalSinceNow) * 1_000_000_000)) }
                    catch { return }
                }
            }
            .task(id: "\(phase == .active)/\(menus.preferences.contains(.nasihat))/\(nasihat.isReady)/\(nasihat.revision)/\(adviceAlerts.status.rawValue)/\(clockRevision)") {
                guard phase == .active else { return }
                guard menus.preferences.contains(.nasihat), nasihat.isReady else { return }
                while !Task.isCancelled {
                    let instant = Date()
                    nasihat.refresh(at: instant)
                    adviceAlerts.refresh(state: nasihat.state)
                    publishDashboard()
                    guard let next = nasihat.state.queue.nextRefresh(after: instant) else { return }
                    // A failed disk commit may leave an already-due item unactivated.
                    // Retry it with backoff instead of spinning at a past deadline.
                    let minimumDelay: TimeInterval = next <= instant ? 60 : 0.01
                    do { try await Task.sleep(nanoseconds: UInt64(max(minimumDelay, next.timeIntervalSinceNow) * 1_000_000_000)) }
                    catch { return }
                }
            }
            .onOpenURL { menus.open($0) }
            .task(id: "\(regionID)/\(preferences.base64EncodedString())/\(phase == .active)/\(menus.preferences.contains(.namoz))/\(budget.prayer)/\(clockRevision)") {
                guard phase == .active, menus.preferences.contains(.namoz),
                      let region = PrayerGroup.catalog.lazy.flatMap(\.regions).first(where: { $0.id == regionID }) else { return }
                let settings = WidgetSettings(region: region, preferences: PrayerPreferences(data: preferences))
                alerts.notificationLimit = budget.prayer
                if settings.saveIfChanged() { WidgetCenter.shared.reloadTimelines(ofKind: WidgetSettings.kind) }
                while !Task.isCancelled {
                    let now = Date()
                    alerts.refresh(region: region, data: preferences, date: now)
                    let midnight = PrayerClock.calendar.startOfDay(for: PrayerClock.tomorrow(now))
                    do { try await Task.sleep(nanoseconds: UInt64(max(1, midnight.timeIntervalSinceNow) * 1_000_000_000)) }
                    catch { return }
                }
            }
    }
    @ViewBuilder private func screen(_ module: AppModule) -> some View {
        switch module {
        case .namoz: PrayerTimesView()
        case .qori: LibraryView()
        case .nasihat: NasihatView()
        case .hisob: HisobView().id(menus.ledgerNavigationID)
        case .eslatmalar: ReminderListView()
        }
    }
    private var reminderTaskKey: ReminderRefreshKey {
        ReminderRefreshKey(active: phase == .active, enabled: menus.preferences.contains(.eslatmalar),
                           regionID: regionID, preferences: preferences, items: prayerItems,
                           browsingDay: reminderPrayers.browsingDay.map(ReminderCalendar.key), clockRevision: clockRevision)
    }
    private var activeVird: VirdPlan? {
        guard menus.preferences.contains(.qori), let plan = vird.plan,
              plan.settings.notificationsEnabled, !plan.isComplete else { return nil }
        return plan
    }
    private var budget: VirdNotificationBudget {
        VirdNotificationBudget(enabled: activeVird != nil, menus: menus.preferences)
    }
    private var prayerItems: [PersonalReminder] {
        var items = menus.preferences.contains(.eslatmalar) ? reminders.state.items : []
        if let plan = activeVird, plan.settings.start.timeKind == .prayer {
            var item = plan.settings.start
            item.repeatRule = .daily
            item.startDate = plan.started
            items.append(item)
        }
        return items
    }
    private struct VirdTaskKey: Equatable {
        let active: Bool
        let plan: VirdPlan?
        let budget: Int
        let region: String
        let preferences: Data
        let prayerRevision: Int
        let prayerIssue: String?
        let authorization: Int
        let clockRevision: Int
    }
    private var virdTaskKey: VirdTaskKey {
        .init(active: phase == .active, plan: activeVird, budget: budget.vird, region: regionID,
              preferences: preferences, prayerRevision: reminderPrayers.revision, prayerIssue: reminderPrayers.issue,
              authorization: virdNotifications.status.rawValue, clockRevision: clockRevision)
    }
    private struct PlanKey: Equatable {
        let active: Bool
        let enabled: Bool
        let state: ReminderState
        let region: String
        let preferences: Data
        let prayerRevision: Int
        let clockRevision: Int
        let notificationLimit: Int?
    }
    private var planKey: PlanKey {
        .init(active: phase == .active, enabled: menus.preferences.contains(.eslatmalar) && reminders.isAvailable,
              state: reminders.state, region: regionID, preferences: preferences,
              prayerRevision: reminderPrayers.revision, clockRevision: clockRevision, notificationLimit: budget.reminders)
    }
    private func installReminderPlan(_ plan: ReminderSchedule.Plan) {
        reminderPlan = plan
        applyNotifications(plan)
        publishDashboard()
    }
    private func applyNotifications(_ plan: ReminderSchedule.Plan) {
        reminderNotifications.refresh(state: reminders.state, events: plan.notifications,
                                      enabled: menus.preferences.contains(.eslatmalar) && reminders.isAvailable,
                                      limit: budget.reminders)
    }
    private func applyModules() {
        alerts.setEnabled(menus.preferences.contains(.namoz))
        adviceAlerts.setEnabled(menus.preferences.contains(.nasihat))
        nasihat.setEnabled(menus.preferences.contains(.nasihat), disabledAt: menus.preferences.disabledAt[.nasihat])
    }
    private func publishDashboard() {
        let now = Date()
        // Keep the previous display data while a store is loading or recovering.
        let changed = try? SharedDashboardStore.shared.updateSnapshot { snapshot in
            updateDashboard(&snapshot, at: now)
        }
        if changed == true { WidgetCenter.shared.reloadAllTimelines() }
    }
    private func updateDashboard(_ snapshot: inout DashboardSnapshot, at now: Date) {
        snapshot.voiceEnabled = voiceEnabled && menus.preferences.contains(.hisob)
        if #available(iOS 18, *) {
            let enabled = snapshot.voiceEnabled
            LedgerVoiceRecorder.shared.updateWidgetSnapshot(&snapshot, enabled: enabled)
        }
        if !menus.preferences.contains(.nasihat) {
            snapshot.advice = []
        } else if nasihat.isReady {
            snapshot.advice = DashboardSnapshot.widgetAdvice(nasihat.state.queue.items.map { item in
                .init(title: item.advice.book.title, text: String(item.advice.passage.text.prefix(700)),
                      due: item.dueAt, readAt: item.readAt, activatedAt: item.activatedAt)
            }, at: now)
        }
        if !menus.preferences.contains(.eslatmalar) || !reminders.isAvailable {
            snapshot.reminders = []
        } else if let reminderPlan {
            snapshot.reminders = reminderPlan.widget.map {
                .init(id: $0.id, title: $0.reminder.title, note: $0.reminder.note, due: $0.due)
            }
        }
    }
}

#if DEBUG && targetEnvironment(simulator)
private struct HisobHistoryPreview: View {
    @StateObject private var ledger: LedgerStore
    @StateObject private var processor: LedgerVoiceProcessor

    private let sampleLoans: Bool

    init(sampleLoans: Bool = false) {
        self.sampleLoans = sampleLoans
        let store = Self.makeStore(sampleLoans: sampleLoans)
        _ledger = StateObject(wrappedValue: store)
        _processor = StateObject(wrappedValue: LedgerVoiceProcessor(ledger: store) { _ in
            .init(transcript: "Somsaga 20 ming so‘m.",
                  items: [.init(label: "Somsa", amount: "20000", kind: .expense, categoryID: "expense.food")])
        })
    }

    private static func makeStore(sampleLoans: Bool) -> LedgerStore {
        let dailyLoans = ProcessInfo.processInfo.arguments.contains("-sampleDailyLoans")
        if dailyLoans || ProcessInfo.processInfo.arguments.contains("-sampleDailyTotals") {
            let store = LedgerStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
            func add(_ day: String, _ category: String, _ amount: String, _ note: String) {
                let date = LedgerDate.date(LedgerMonth().key + "-" + day)!
                let kind: LedgerKind = category.hasPrefix("income.") ? .income : .expense
                let due = category == kind.loanCategoryID ? LedgerDate.date(LedgerMonth().key + "-18") : nil
                store.saveEntry(kind: kind, amount: amount, categoryID: category, note: note, date: date, dueDate: due)
            }
            if dailyLoans {
                add("09", "expense.loan", "80000", "Ali")
                add("09", "income.loan", "200000", "Anvar")
                add("10", "expense.loan", "2000000", "Do‘stimga berdim")
                add("10", "expense.food", "30000", "Tushlik")
                add("10", "income.extra", "1000000", "Tushum")
                return store
            }
            add("05", "income.gift", "800000", "Sovg‘a")
            add("06", "expense.shopping", "125000", "Bozor")
            add("07", "expense.transport", "100000", "Taksi")
            add("07", "expense.shopping", "250000", "Bozor")
            add("07", "income.salary", "1500000", "Oylik")
            add("08", "expense.other", "883", "Xizmat haqi")
            add("08", "expense.transport", "1500", "Avtobus")
            add("08", "income.extra", "15772", "Keshbek")
            return store
        }
        guard sampleLoans else {
            return LedgerStore(directory: URL.cachesDirectory.appendingPathComponent("HisobHistoryPreview"))
        }
        let store = LedgerStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        if let encoded = ProcessInfo.processInfo.environment["HISOB_TEST_VOICE_AUDIO"],
           let data = Data(base64Encoded: encoded) {
            let id = UUID()
            let audio = store.voiceFile(id)
            do {
                try FileManager.default.createDirectory(at: audio.deletingLastPathComponent(), withIntermediateDirectories: true)
                if ProcessInfo.processInfo.environment["HISOB_TEST_VOICE_RAW_BATCH"] == "1" {
                    for _ in 0..<3 {
                        let raw = UUID()
                        try data.write(to: store.voiceFile(raw))
                        try store.registerRecording(raw, mode: .recordOnly)
                    }
                    return store
                }
                try data.write(to: audio)
                try store.registerRecording(id)
                try store.updateVoiceDraft(id) { $0.receive(.init(transcript: "Somsaga 20 ming, choyga 5 ming.",
                    items: [.init(label: "Somsa", amount: "20000", kind: .expense, categoryID: "expense.food"),
                            .init(label: "Choy", amount: "5000", kind: .expense, categoryID: "expense.food")])) }
                if ProcessInfo.processInfo.environment["HISOB_TEST_VOICE_BATCH"] == "1" {
                    let taxi = UUID()
                    try data.write(to: store.voiceFile(taxi))
                    try store.registerRecording(taxi, mode: .recordOnly)
                    try store.updateVoiceDraft(taxi) { $0.receive(.init(transcript: "Taksiga 15 ming so‘m.",
                        items: [.init(label: "Taksi", amount: "15000", kind: .expense, categoryID: "expense.transport")])) }
                    let raw = UUID()
                    try data.write(to: store.voiceFile(raw))
                    try store.registerRecording(raw, mode: .recordOnly)
                }
            } catch { preconditionFailure("Voice UI fixture: \(error)") }
            return store
        }
        let today = Date()
        let start = LedgerDate.calendar.date(byAdding: .day, value: -7, to: today)!
        let yesterday = LedgerDate.calendar.date(byAdding: .day, value: -1, to: today)!
        store.saveEntry(kind: .expense, amount: "200000", categoryID: LedgerKind.expense.loanCategoryID,
                        note: "Ali", date: start, dueDate: yesterday)
        if let loan = store.state.entries.first {
            store.saveEntry(kind: .income, amount: "50000", categoryID: LedgerKind.income.loanCategoryID,
                            note: loan.note, date: today, loanID: loan.id)
        }
        let nextWeek = LedgerDate.calendar.date(byAdding: .day, value: 7, to: today)!
        store.saveEntry(kind: .expense, amount: "75000", categoryID: LedgerKind.expense.loanCategoryID,
                        note: "Ustaxona uchun qarz", date: start, dueDate: nextWeek)
        store.saveEntry(kind: .income, amount: "300000", categoryID: LedgerKind.income.loanCategoryID,
                        note: "Dilnoza", date: start, dueDate: today)
        return store
    }

    var body: some View {
        Group {
            if sampleLoans {
                HisobView()
            } else {
                NavigationStack { LedgerHistoryView(initial: ledger.defaultFilter) }
            }
        }.environmentObject(ledger).environmentObject(processor)
    }
}
#endif
