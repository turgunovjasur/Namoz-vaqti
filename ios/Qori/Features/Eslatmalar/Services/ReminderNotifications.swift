import Foundation
import Combine
import UserNotifications

@MainActor
final class ReminderNotifications: ObservableObject {
    nonisolated static let prefix = "eslatma."
    nonisolated static let category = "PERSONAL_REMINDER"
    @Published private(set) var status: UNAuthorizationStatus = .notDetermined
    @Published private(set) var issue: String?
    @Published private(set) var scheduledThrough: Date?
    private let center = UNUserNotificationCenter.current()
    private var task: Task<Void, Never>?

    func requestPermission() async {
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
            issue = status == .denied ? "Bildirishnomalarga ruxsat berish uchun iPhone sozlamalarini oching." : nil
        } catch { issue = "Bildirishnoma ruxsatini tekshirib bo‘lmadi." }
    }
    nonisolated static func request(_ occurrence: ReminderOccurrence, sound: Bool) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = occurrence.reminder.title
        content.body = occurrence.reminder.note.isEmpty ? occurrence.reminder.timingLabel : occurrence.reminder.note
        content.threadIdentifier = "eslatmalar"
        content.categoryIdentifier = category
        content.userInfo = ["reminderID": occurrence.reminder.id.uuidString, "reminderDay": ReminderCalendar.key(occurrence.day), "reminderDue": occurrence.due.timeIntervalSince1970]
        if sound { content.sound = .default }
        var components = ReminderCalendar.calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: occurrence.due)
        components.timeZone = ReminderCalendar.calendar.timeZone
        return UNNotificationRequest(identifier: prefix + occurrence.id, content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
    }
    func refresh(state: ReminderState, events: [ReminderOccurrence], enabled: Bool, limit: Int? = nil) {
        let previous = task
        previous?.cancel()
        task = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            let categories = await center.notificationCategories()
            let displayOnly = UNNotificationCategory(identifier: Self.category, actions: [], intentIdentifiers: [])
            center.setNotificationCategories(Set(categories.filter { $0.identifier != Self.category }).union([displayOnly]))
            let pending = await center.pendingNotificationRequests()
            let settings = await center.notificationSettings()
            guard !Task.isCancelled else { return }
            status = settings.authorizationStatus
            let allowed = [.authorized, .provisional, .ephemeral].contains(status)
            let active = enabled && state.notificationsEnabled
            // Reserve 40 prayer + 3 advice requests; other unknown requests reduce our allocation.
            let other = pending.filter { !$0.identifier.hasPrefix(Self.prefix) && !$0.identifier.hasPrefix("namoz.") && !$0.identifier.hasPrefix("nasihat.") }.count
            let otherCount = pending.filter { !$0.identifier.hasPrefix(Self.prefix) }.count
            let capacity = limit.map { max(0, min($0, 64 - otherCount)) } ??
                ReminderSchedule.notificationCapacity(otherCount: otherCount, unknownCount: other)
            let upcoming = events.filter { $0.due > Date() }
            let desired = active && allowed ? Array(upcoming.prefix(capacity)).map { Self.request($0, sound: state.soundEnabled) } : []
            let ids = Set(desired.map(\.identifier))
            center.removePendingNotificationRequests(withIdentifiers: pending.filter { $0.identifier.hasPrefix(Self.prefix) && !ids.contains($0.identifier) }.map(\.identifier))
            let delivered = await center.deliveredNotifications()
            let validItems = Set(state.items.map { $0.id.uuidString })
            let completed = Set(state.history.map { Self.prefix + $0.id })
            center.removeDeliveredNotifications(withIdentifiers: delivered.filter {
                $0.request.identifier.hasPrefix(Self.prefix) && (!active || completed.contains($0.request.identifier) ||
                    !validItems.contains($0.request.content.userInfo["reminderID"] as? String ?? ""))
            }.map { $0.request.identifier })
            guard !Task.isCancelled else { return }
            do {
                for request in desired {
                    try Task.checkCancellation()
                    let old = pending.first { $0.identifier == request.identifier }
                    if old?.content == request.content && old?.trigger == request.trigger { continue }
                    try await center.add(request)
                }
                try Task.checkCancellation()
                scheduledThrough = desired.isEmpty ? nil : upcoming.prefix(capacity).last?.due
                issue = active && !allowed && !state.items.isEmpty ?
                    "Eslatmalar saqlandi. Xabar olish uchun bildirishnomalarga ruxsat bering." : nil
                if active && allowed && capacity == 0 && !upcoming.isEmpty { issue = "Bildirishnomalar navbati to‘la. Keyinroq ilovani qayta oching." }
            } catch {
                if !Task.isCancelled { issue = "Ayrim bildirishnomalar rejalashtirilmadi. Qayta urinib ko‘ring." }
            }
        }
    }
}
