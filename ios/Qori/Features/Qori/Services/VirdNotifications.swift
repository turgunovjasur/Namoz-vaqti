import Combine
import Foundation
import UserNotifications

struct VirdNotificationResponse {
    let planID: UUID
    let pages: ClosedRange<Int>

    init?(userInfo: [AnyHashable: Any]) {
        guard let id = userInfo["virdPlan"] as? String, let planID = UUID(uuidString: id),
              let first = userInfo["virdFirst"] as? Int, let last = userInfo["virdLast"] as? Int,
              first >= 1, first <= last, last <= 604 else { return nil }
        self.planID = planID
        pages = first...last
    }

    func matches(_ plan: VirdPlan?, at date: Date) -> Bool {
        guard let plan, plan.id == planID else { return false }
        return plan.assignment(on: date) == pages || plan.overdue(on: date).contains(pages)
    }
}

/// The notification center has one 64-request queue for the whole app. Keep
/// the current allocations when Vird is off; with Vird on, each active feature
/// can populate its share even if the other schedulers run at the same time.
struct VirdNotificationBudget: Equatable {
    let prayer: Int
    let reminders: Int?
    let loans: Int
    let vird: Int

    init(enabled: Bool, menus: MenuPreferences) {
        let personal = menus.contains(.eslatmalar)
        guard enabled else {
            prayer = personal ? 40 : 60
            reminders = nil
            loans = 64
            vird = 0
            return
        }
        prayer = personal ? 28 : 40
        reminders = 12
        let remaining = 64 - (menus.contains(.namoz) ? prayer : 0)
            - (personal ? 12 : 0) - (menus.contains(.nasihat) ? 3 : 0)
        loans = remaining - 12
        vird = menus.contains(.hisob) ? 12 : remaining
    }
}

@MainActor
final class VirdNotifications: ObservableObject {
    @Published private(set) var status: UNAuthorizationStatus = .notDetermined
    @Published private(set) var issue: String?
    @Published private(set) var scheduledThrough: Date?
    @Published var openedPages: ClosedRange<Int>?
    private(set) var openedPlanID: UUID?
    private let center = UNUserNotificationCenter.current()

    func open(_ response: VirdNotificationResponse, plan: VirdPlan?) {
        guard response.matches(plan, at: Date()) else { return }
        openedPlanID = response.planID
        openedPages = response.pages
    }

    func requestPermission() async {
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
        } catch {
            issue = "Bildirishnoma ruxsatini tekshirib bo‘lmadi."
        }
    }

    /// Start each window at its fixed or prayer-relative instant. An end before
    /// the start spans midnight. After midnight the reader owes the new day's pages.
    nonisolated static func requests(for plan: VirdPlan, now: Date, limit: Int,
                                     prayerTime: ReminderSchedule.PrayerResolver) -> [UNNotificationRequest] {
        guard limit > 0, plan.settings.notificationsEnabled else { return [] }
        let repeating = repeatingRequests(for: plan, now: now, limit: limit)
        let datedLimit = limit - repeating.requests.count
        if repeating.complete || datedLimit == 0 { return repeating.requests }
        let coveredSlots = repeating.requests.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.dateComponents }
        let settings = plan.settings
        let calendar = ReminderCalendar.calendar
        let anchor = max(ReminderCalendar.start(now), plan.started)
        var requests: [Date: UNNotificationRequest] = [:]
        // Include yesterday so the tail of an overnight window survives an app restart.
        for shift in -1..<60 {
            let day = ReminderCalendar.adding(shift, to: anchor)
            guard day >= plan.started else { continue }
            for fire in windowTimes(settings: settings, on: day, prayerTime: prayerTime) {
                let clock = calendar.dateComponents([.hour, .minute, .weekday], from: fire)
                let covered = coveredSlots.contains {
                    $0.hour == clock.hour && $0.minute == clock.minute && ($0.weekday == nil || $0.weekday == clock.weekday)
                }
                if fire > now, !covered, let pages = plan.assignment(on: fire) {
                    requests[fire] = request(for: plan, pages: pages, fire: fire, repeats: false)
                }
            }
            if requests.count >= datedLimit { break }
        }
        return repeating.requests + requests.keys.sorted().prefix(datedLimit).compactMap { requests[$0] }
    }

    nonisolated static func windowTimes(settings: VirdSettings, on day: Date,
                                        prayerTime: ReminderSchedule.PrayerResolver) -> [Date] {
        guard let start = settings.start.due(on: day, dayKey: ReminderCalendar.key(day), prayerTime: prayerTime) else { return [] }
        guard settings.hours > 0 else { return [start] }
        let minute = min(1439, max(0, settings.endMinute))
        guard var end = ReminderCalendar.calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: start)
        else { return [] }
        if end <= start { end = ReminderCalendar.adding(1, to: end) }
        return Array(stride(from: start, to: end, by: Double(settings.hours) * 3600))
    }

    // A time that already passed today can repeat starting tomorrow, even if
    // confirmation silences the remaining times today.
    private nonisolated static func repeatingRequests(for plan: VirdPlan, now: Date, limit: Int)
    -> (requests: [UNNotificationRequest], complete: Bool) {
        let settings = plan.settings
        guard plan.mode == .daily, settings.start.timeKind == .fixed else { return ([], false) }
        let start = settings.start.hour * 60 + settings.start.minute
        let end = settings.endMinute > start ? settings.endMinute : settings.endMinute + 1440
        let interval = settings.hours > 0 ? settings.hours * 60 : 1440
        let slots = Array(stride(from: start, to: end, by: interval))
        let calendar = ReminderCalendar.calendar
        let tomorrow = ReminderCalendar.adding(1, to: ReminderCalendar.start(now))
        let futurePages = plan.assignment(on: tomorrow)
        var safe: [UNNotificationRequest] = []
        for slot in slots {
            let minute = slot % 1440
            let parts = DateComponents(timeZone: calendar.timeZone, hour: minute / 60, minute: minute % 60, second: 0)
            guard let fire = calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime),
                  ReminderCalendar.adding(slot >= 1440 ? -1 : 0, to: ReminderCalendar.start(fire)) >= plan.started,
                  let pages = plan.assignment(on: fire), pages == futurePages else { continue }
            safe.append(request(for: plan, pages: pages, fire: fire, repeats: true))
        }
        if safe.count == slots.count && safe.count <= limit { return (safe, true) }
        if !safe.isEmpty {
            // Keep space for the earliest uncovered times even with a dense window.
            let count = safe.count < limit ? safe.count : max(1, limit / 2)
            return (Array(safe.prefix(count)), false)
        }

        // Before the first firing, every daily trigger would alert again today.
        // First-slot weekly triggers for upcoming weekdays survive a long absence.
        // Dated requests cover the remaining occurrences within the available queue.
        guard plan.pagesRead(on: now) > 0, limit >= 2 else { return ([], false) }
        guard let pages = plan.assignment(on: tomorrow),
              let firstMinute = slots.map({ $0 % 1440 }).min() else { return ([], false) }
        let weekdayCount = min(6, limit / 2)
        for shift in 0..<weekdayCount {
            let day = ReminderCalendar.adding(shift, to: tomorrow)
            if let fire = calendar.date(bySettingHour: firstMinute / 60, minute: firstMinute % 60, second: 0, of: day) {
                safe.append(request(for: plan, pages: pages, fire: fire, repeats: true, weekly: true))
            }
        }
        return (safe, false)
    }

    private nonisolated static func request(for plan: VirdPlan, pages: ClosedRange<Int>, fire: Date,
                                            repeats: Bool, weekly: Bool = false) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Xatm rejasi"
        content.body = pages.lowerBound == pages.upperBound ? "Bugun \(pages.lowerBound)-sahifani o‘qing." :
            "Bugun \(pages.lowerBound)–\(pages.upperBound)-sahifalarni o‘qing."
        content.threadIdentifier = "vird"
        content.userInfo = ["virdPlan": plan.id.uuidString, "virdFirst": pages.lowerBound, "virdLast": pages.upperBound]
        if plan.settings.soundEnabled { content.sound = .default }
        let calendar = ReminderCalendar.calendar
        let fields: Set<Calendar.Component> = repeats ? [.hour, .minute, .second] : [.year, .month, .day, .hour, .minute, .second]
        var parts = calendar.dateComponents(fields, from: fire)
        parts.timeZone = calendar.timeZone
        if weekly { parts.weekday = calendar.component(.weekday, from: fire) }
        let recurrence = parts.weekday.map { "weekday.\($0)" } ?? "daily"
        let key = repeats ? "\(recurrence).\(parts.hour!).\(parts.minute!)" : String(Int(fire.timeIntervalSince1970))
        return UNNotificationRequest(identifier: "vird.\(plan.id.uuidString).\(key)", content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: repeats))
    }

    private var queue: Task<Void, Never>?

    nonisolated static func datedCoverage(_ requests: [UNNotificationRequest]) -> Date? {
        requests.compactMap { request in
            guard let trigger = request.trigger as? UNCalendarNotificationTrigger, !trigger.repeats else { return nil }
            return ReminderCalendar.calendar.date(from: trigger.dateComponents)
        }.max()
    }

    func refresh(plan: VirdPlan?, limit: Int, prayerTime: @escaping ReminderSchedule.PrayerResolver,
                 prayerIssue: String?) async {
        let previous = queue
        previous?.cancel()
        queue = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            if await reconcile(plan: plan, limit: limit, prayerTime: prayerTime, prayerIssue: prayerIssue) {
                // Other queues may still be releasing slots from their old allocations.
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                _ = await reconcile(plan: plan, limit: limit, prayerTime: prayerTime, prayerIssue: prayerIssue)
            }
        }
        await queue?.value
    }

    private func reconcile(plan: VirdPlan?, limit: Int, prayerTime: ReminderSchedule.PrayerResolver,
                           prayerIssue: String?) async -> Bool {
        let pending = await center.pendingNotificationRequests()
        let settings = await center.notificationSettings()
        let delivered = await center.deliveredNotifications()
        guard !Task.isCancelled else { return false }
        status = settings.authorizationStatus
        #if os(iOS)
        let allowed = [.authorized, .provisional, .ephemeral].contains(status)
        #else
        let allowed = [.authorized, .provisional].contains(status)
        #endif
        let activePlan = plan.flatMap { $0.settings.notificationsEnabled ? $0 : nil }
        let now = Date()
        let own = pending.filter { $0.identifier.hasPrefix("vird.") }
        let capacity = min(limit, max(0, 64 - (pending.count - own.count)))
        let desired = allowed ? activePlan.map { Self.requests(for: $0, now: now, limit: capacity, prayerTime: prayerTime) } ?? [] : []
        let wanted = Set(desired.map(\.identifier))
        center.removePendingNotificationRequests(withIdentifiers: own.map(\.identifier).filter { !wanted.contains($0) })
        center.removeDeliveredNotifications(withIdentifiers: delivered.compactMap {
            guard $0.request.identifier.hasPrefix("vird."),
                  VirdNotificationResponse(userInfo: $0.request.content.userInfo)?.matches(activePlan, at: now) != true
            else { return nil }
            return $0.request.identifier
        })
        guard activePlan != nil else { issue = nil; scheduledThrough = nil; return false }
        guard allowed else {
            issue = "Vird eslatmalarini olish uchun bildirishnomalarga ruxsat bering."
            scheduledThrough = nil
            return false
        }
        do {
            for request in desired {
                try Task.checkCancellation()
                let old = own.first { $0.identifier == request.identifier }
                if old?.content == request.content && old?.trigger == request.trigger { continue }
                try await center.add(request)
            }
            try Task.checkCancellation()
            scheduledThrough = Self.datedCoverage(desired)
            if capacity == 0 {
                issue = "Bildirishnomalar navbati to‘la. Keyinroq ilovani qayta oching."
            } else if let start = activePlan?.settings.start, start.timeKind == .prayer, prayerTime(start.prayer, now) == nil {
                issue = prayerIssue ?? "Bugungi namoz jadvali mavjud emas. Hududni yoki internet ulanishini tekshiring."
            } else {
                issue = prayerIssue
            }
            return capacity < limit
        } catch {
            if !Task.isCancelled { issue = "Vird eslatmasini rejalashtirib bo‘lmadi. Ilovani qayta oching." }
            return false
        }
    }
}
