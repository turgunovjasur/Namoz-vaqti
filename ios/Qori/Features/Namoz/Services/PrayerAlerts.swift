import AlarmKit
import CryptoKit
import SwiftUI
import UserNotifications

private struct AlertProblem: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private extension PrayerEvent {
    var alarmID: UUID {
        let bytes = Array(SHA256.hash(data: Data(id.utf8)).prefix(16))
        return bytes.withUnsafeBufferPointer { NSUUID(uuidBytes: $0.baseAddress!) as UUID }
    }

    func notify(using center: UNUserNotificationCenter) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = "\(region.name) · \(PrayerClock.time(fire.addingTimeInterval(advance ? Double(preference.reminder * 60) : 0)))"
        if kind == .chime { content.sound = UNNotificationSound(named: UNNotificationSoundName("prayer-chime.wav")) }
        var components = PrayerClock.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        components.timeZone = PrayerClock.calendar.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

struct PersonalReminderResponse {
    let reminderID: UUID
    let day: String
    let due: Date
    let action: String
}

@available(iOS 26, *)
private struct PrayerAlarmMetadata: AlarmMetadata {}

@MainActor
final class PrayerAlerts: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    struct Coverage {
        let regionID: String
        let preferences: Data
        let notification: Date?
        let alarm: Date?
        let alarmReadFailed: Bool
    }
    @Published private(set) var coverage: Coverage?
    @Published var issue: String?
    @Published var nasihatNotificationID: String?
    @Published var reminderResponse: PersonalReminderResponse?
    @Published var virdResponse: VirdNotificationResponse?
    var notificationLimit = 40
    private var queue: Task<Void, Never>?
    private var enabled = true
    private let center = UNUserNotificationCenter.current()
    static var supportsAlarms: Bool {
        if #available(iOS 26, *) { return true }
        return false
    }
    override init() {
        super.init()
        center.delegate = self
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                             withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let menus = SharedDashboardStore.shared.preferences()
        let id = notification.request.identifier
        let disabled = (id.hasPrefix("namoz.") && !menus.contains(.namoz)) ||
            (id.hasPrefix("nasihat.") && !menus.contains(.nasihat)) ||
            (id.hasPrefix("eslatma.") && !menus.contains(.eslatmalar)) ||
            (id.hasPrefix("vird.") && !menus.contains(.qori))
        var presentation: UNNotificationPresentationOptions = [.banner, .list, .sound]
        if id.hasPrefix("vird."), notification.request.content.sound == nil { presentation.remove(.sound) }
        completionHandler(disabled ? [] : presentation)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                             withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let route = VirdNotificationResponse(userInfo: info) {
            Task { @MainActor in
                if SharedDashboardStore.shared.preferences().contains(.qori) { virdResponse = route }
                completionHandler()
            }
            return
        }
        if let rawID = info["reminderID"] as? String, let id = UUID(uuidString: rawID),
           let day = info["reminderDay"] as? String, let due = info["reminderDue"] as? Double {
            Task { @MainActor in
                if SharedDashboardStore.shared.preferences().contains(.eslatmalar) {
                    reminderResponse = .init(reminderID: id, day: day, due: Date(timeIntervalSince1970: due), action: response.actionIdentifier)
                }
                completionHandler()
            }
            return
        }
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let id = response.notification.request.content.userInfo["adviceDeliveryID"] as? String else {
            completionHandler()
            return
        }
        Task { @MainActor in
            // This delegate also owns prayer presentation; tapping never confirms reading.
            if SharedDashboardStore.shared.preferences().contains(.nasihat) { nasihatNotificationID = id }
            completionHandler()
        }
    }

    static func authorize(_ value: PrayerPreference, replacing old: PrayerPreference) async throws {
        if value.usesNotifications && (!old.usesNotifications || old.signal != value.signal || old.reminder != value.reminder) {
            guard try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) else {
                throw AlertProblem(message: "Bildirishnomalarga ruxsat berish uchun iPhone sozlamalarini oching.")
            }
        }
        if value.signal == .alarm && old.signal != .alarm {
            if #available(iOS 26, *), try await AlarmManager.shared.requestAuthorization() == .authorized { return }
            throw AlertProblem(message: "Uyg‘otuvchi signal uchun iPhone sozlamalarida ruxsat bering.")
        }
    }

    func setEnabled(_ value: Bool) {
        enabled = value
        guard !value else { return }
        coverage = nil
        issue = nil
        let previous = queue
        previous?.cancel()
        queue = Task {
            await previous?.value
            let pending = await center.pendingNotificationRequests()
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("namoz.") })
            let delivered = await center.deliveredNotifications()
            center.removeDeliveredNotifications(withIdentifiers: delivered.map { $0.request.identifier }.filter { $0.hasPrefix("namoz.") })
            UserDefaults.standard.removeObject(forKey: "namoz.alertPlan")
            if #available(iOS 26, *), AlarmManager.shared.authorizationState == .authorized {
                do {
                    for alarm in try AlarmManager.shared.alarms { try AlarmManager.shared.cancel(id: alarm.id) }
                } catch { issue = "Namoz signallarini o‘chirib bo‘lmadi. \(error.localizedDescription)" }
            }
        }
    }

    func refresh(region: PrayerRegion, data: Data, date: Date) {
        guard enabled else { return }
        let previous = queue
        previous?.cancel()
        queue = Task {
            await previous?.value
            guard !Task.isCancelled, enabled else { return }
            do {
                try await reconcile(region: region, data: data, date: date)
                if !Task.isCancelled { issue = nil }
            } catch {
                if !Task.isCancelled { issue = error.localizedDescription }
            }
            guard !Task.isCancelled, enabled else { return }
            await readCoverage(region: region, data: data)
        }
    }

    private func reconcile(region: PrayerRegion, data: Data, date: Date) async throws {
        // Trim an older, larger allocation before any timetable/network await.
        await trimNotificationBudget()
        try Task.checkCancellation()
        let preferences = PrayerPreferences(data: data)
        // Invalidate the old town's or old preferences' alerts even when the new timetable is offline.
        let signature = region.id + data.base64EncodedString()
        let changed = UserDefaults.standard.string(forKey: "namoz.alertPlan") != signature
        if changed {
            try await apply(nil)
            UserDefaults.standard.set(signature, forKey: "namoz.alertPlan")
        }
        guard preferences.hasAlerts else { return }
        let plan = try await PrayerAlertPlan(region: region, preferences: preferences, now: date) { day in
            try await PrayerMonth.load(slug: region.slug, date: day, requiringDay: false)
        }
        try Task.checkCancellation()
        try await apply(plan)
        if plan.incomplete { throw AlertProblem(message: "Ayrim kunlar uchun namoz jadvali yuklanmagan.") }
    }

    private func apply(_ plan: PrayerAlertPlan?) async throws {
        let events = plan?.events ?? []
        let limit = notificationLimit
        let notifications = events.filter { $0.kind != .alarm }
        let pending = await center.pendingNotificationRequests()
        let old = pending.filter { $0.identifier.hasPrefix("namoz.") }
        let existing = Set(old.map(\.identifier))
        try Task.checkCancellation()
        var candidates = Dictionary(uniqueKeysWithValues: notifications.map { ($0.id, $0.fire) })
        for request in old where candidates[request.identifier] == nil {
            if let fire = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate(),
               plan?.shouldPreserve(fire: fire, matches: { $0.id == request.identifier }) == true {
                candidates[request.identifier] = fire
            }
        }
        let otherCount = pending.count - old.count
        let selected = PrayerAlertPlan.notificationIDs(candidates, limit: limit, otherCount: otherCount)
        center.removePendingNotificationRequests(withIdentifiers: Array(existing.subtracting(selected)))
        var errors: [String] = []
        if !notifications.isEmpty {
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .denied {
                errors.append("Bildirishnomalar uchun iPhone sozlamalarida ruxsat bering.")
            } else {
                for event in notifications where selected.contains(event.id) && !existing.contains(event.id) {
                    try Task.checkCancellation()
                    do { try await event.notify(using: center) }
                    catch { errors.append("Bildirishnomani rejalashtirib bo‘lmadi."); break }
                }
            }
        }
        if #available(iOS 26, *) {
            do { try await updateAlarms(events.filter { $0.kind == .alarm }, plan: plan) }
            catch { errors.append(error.localizedDescription) }
        }
        if !errors.isEmpty { throw AlertProblem(message: errors.joined(separator: " ")) }
    }

    private func trimNotificationBudget() async {
        let limit = notificationLimit
        let pending = await center.pendingNotificationRequests()
        guard !Task.isCancelled else { return }
        let own = pending.filter { $0.identifier.hasPrefix("namoz.") }.sorted {
            (($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantFuture) <
                (($1.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantFuture)
        }
        center.removePendingNotificationRequests(withIdentifiers: own.dropFirst(limit).map(\.identifier))
    }

    @available(iOS 26, *)
    private func updateAlarms(_ events: [PrayerEvent], plan: PrayerAlertPlan?) async throws {
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else {
            if events.isEmpty { return }
            throw AlertProblem(message: "Uyg‘otuvchi signal uchun iPhone sozlamalarida ruxsat bering.")
        }
        var installed = try manager.alarms
        #if DEBUG
        installed.removeAll { $0.id == Self.testID }
        #endif
        let existing = Set(installed.map(\.id))
        let wanted = Set(events.map(\.alarmID))
        for alarm in installed where !wanted.contains(alarm.id) {
            if case let .fixed(fire) = alarm.schedule,
               plan?.shouldPreserve(fire: fire, matches: { $0.kind == .alarm && $0.alarmID == alarm.id }) == true { continue }
            try manager.cancel(id: alarm.id)
        }
        for event in events where !existing.contains(event.alarmID) {
            try Task.checkCancellation()
            do { try await scheduleAlarm(id: event.alarmID, date: event.fire, name: event.title) }
            catch AlarmManager.AlarmError.maximumLimitReached { break }
        }
    }

    private func readCoverage(region: PrayerRegion, data: Data) async {
        let preferences = PrayerPreferences(data: data)
        guard preferences.hasAlerts,
              UserDefaults.standard.string(forKey: "namoz.alertPlan") == region.id + data.base64EncodedString() else {
            coverage = nil
            return
        }
        let settings = await center.notificationSettings()
        let pending = await center.pendingNotificationRequests()
        let now = Date()
        let notifications = pending.filter { $0.identifier.hasPrefix("namoz." + region.id + ".") }
        var lastNotification: Date?
        if [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) {
            lastNotification = notifications.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }
                .filter { $0 > now }.max()
        }
        var lastAlarm: Date?
        var alarmReadFailed = false
        if #available(iOS 26, *), AlarmManager.shared.authorizationState == .authorized {
            do {
                lastAlarm = try AlarmManager.shared.alarms.compactMap { alarm -> Date? in
                    guard case let .fixed(fire) = alarm.schedule, fire > now else { return nil }
                    let belongsToPlan = Prayer.allCases.contains { prayer in
                        let pref = preferences[prayer]
                        return pref.signal == .alarm && PrayerEvent(region: region, prayer: prayer, fire: fire,
                                                                    preference: pref, advance: false).alarmID == alarm.id
                    }
                    return belongsToPlan ? fire : nil
                }.max()
            } catch { alarmReadFailed = true }
        }
        guard !Task.isCancelled, enabled else { return }
        coverage = Coverage(regionID: region.id, preferences: data, notification: lastNotification,
                            alarm: lastAlarm, alarmReadFailed: alarmReadFailed)
    }

    @available(iOS 26, *)
    private static func makeAlert(title: LocalizedStringResource) -> AlarmPresentation.Alert {
        if #available(iOS 26.1, *) { return .init(title: title) }
        return .init(title: title, stopButton: AlarmButton(text: "To‘xtatish", textColor: .white, systemImageName: "stop.fill"))
    }

    @available(iOS 26, *)
    private func scheduleAlarm(id: UUID, date: Date, name: String) async throws {
        let alert = Self.makeAlert(title: "\(name)")
        let attributes = AlarmAttributes<PrayerAlarmMetadata>(presentation: .init(alert: alert), tintColor: Palette.green)
        _ = try await AlarmManager.shared.schedule(id: id, configuration: .alarm(schedule: .fixed(date), attributes: attributes))
    }

    #if DEBUG
    private static let testID = UUID(uuidString: "BCED0C83-1351-4387-836E-78D305D9FE2A")!

    @available(iOS 26, *)
    func testAlarm(for prayer: Prayer) async throws -> Date {
        let manager = AlarmManager.shared
        guard try await manager.requestAuthorization() == .authorized else {
            throw AlertProblem(message: "Uyg‘otuvchi signal uchun iPhone sozlamalarida ruxsat bering.")
        }
        if try manager.alarms.contains(where: { $0.id == Self.testID }) {
            try manager.cancel(id: Self.testID)
        }
        let date = Date().addingTimeInterval(60)
        try await scheduleAlarm(id: Self.testID, date: date, name: "\(prayer.rawValue) · Sinov signali")
        return date
    }
    #endif
}
