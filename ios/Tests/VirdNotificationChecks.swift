import Foundation
import UserNotifications

@main
struct VirdNotificationChecks {
    static let calendar = ReminderCalendar.calendar

    static func time(_ day: Date, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    static func triggers(_ requests: [UNNotificationRequest]) -> [UNCalendarNotificationTrigger] {
        requests.map { $0.trigger as! UNCalendarNotificationTrigger }
    }

    static func main() {
        let day = ReminderCalendar.date("2026-11-25")!
        let tomorrow = ReminderCalendar.adding(1, to: day)
        let fixed: ReminderSchedule.PrayerResolver = { _, _ in nil }
        var plan = VirdPlan(mode: .daily, pagesPerDay: 3, started: day)
        let requests = VirdNotifications.requests(for: plan, now: time(day, 7), limit: 12, prayerTime: fixed)
        let daily = triggers(requests)
        precondition(daily.count == 4 && daily.allSatisfy(\.repeats))
        precondition(daily.map { $0.dateComponents.hour! } == [8, 12, 16, 20])
        precondition(daily.allSatisfy { $0.dateComponents.timeZone == calendar.timeZone })
        precondition(requests.allSatisfy { $0.content.sound != nil })
        var silentPlan = plan
        silentPlan.settings.soundEnabled = false
        let silent = VirdNotifications.requests(for: silentPlan, now: time(day, 7), limit: 12, prayerTime: fixed)
        precondition(silent.map(\.identifier) == requests.map(\.identifier))
        precondition(triggers(silent).map(\.dateComponents) == daily.map(\.dateComponents))
        precondition(silent.allSatisfy { $0.content.sound == nil })
        var perPage = VirdPlan(pagesPerDay: 2, started: day)
        precondition(perPage.completePage(1, on: day))
        let partial = VirdNotifications.requests(for: perPage, now: time(day, 9), limit: 12, prayerTime: fixed)
        let todays = partial.filter { ($0.trigger as? UNCalendarNotificationTrigger)?.dateComponents.day == 25 }
        precondition(!todays.isEmpty && todays.allSatisfy { $0.content.body == "Bugun 2-sahifani o‘qing." })
        precondition(partial.filter { !todays.contains($0) }.allSatisfy { $0.content.body == "Bugun 2–3-sahifalarni o‘qing." })
        precondition(perPage.completePage(2, on: day) && perPage.completePage(3, on: day))
        let ahead = VirdNotifications.requests(for: perPage, now: time(day, 9), limit: 12, prayerTime: fixed)
        precondition(!ahead.isEmpty && ahead.allSatisfy { $0.content.body == "Bugun 4–5-sahifalarni o‘qing." })
        precondition(triggers(ahead).allSatisfy { $0.dateComponents.day != 25 })
        let received = VirdNotificationResponse(userInfo: requests[0].content.userInfo)!
        precondition(received.matches(plan, at: ReminderCalendar.adding(180, to: day)))
        precondition(!received.matches(VirdPlan(mode: .daily, pagesPerDay: 3, started: day), at: day))
        precondition(plan.complete(1...3, on: day) && !received.matches(plan, at: day))
        let completed = VirdNotifications.requests(for: plan, now: time(day, 9), limit: 3, prayerTime: fixed)
        let mixed = triggers(completed)
        precondition(mixed.count == 3 && mixed[0].repeats && mixed[0].dateComponents.hour == 8)
        precondition(mixed.dropFirst().allSatisfy { !$0.repeats && $0.dateComponents.day == 26 })
        precondition(mixed.dropFirst().map { $0.dateComponents.hour! } == [12, 16])
        precondition(VirdNotifications.datedCoverage(completed) == time(tomorrow, 16))
        precondition(VirdNotifications.datedCoverage(requests) == nil)
        precondition(completed.allSatisfy { VirdNotificationResponse(userInfo: $0.content.userInfo)?.pages == 4...6 })
        let beforeStart = VirdNotifications.requests(for: plan, now: time(day, 6), limit: 12, prayerTime: fixed)
        let early = triggers(beforeStart)
        let weekly = early.filter(\.repeats)
        precondition(weekly.count == 6 && Set(weekly.compactMap { $0.dateComponents.weekday }).count == 6)
        precondition(weekly.allSatisfy { $0.dateComponents.hour == 8 && $0.dateComponents.weekday != calendar.component(.weekday, from: day) })
        let dated = early.filter { !$0.repeats }
        precondition(dated.count == 6 && dated.allSatisfy { $0.dateComponents.hour != 8 })
        precondition(VirdNotifications.datedCoverage(beforeStart) == time(ReminderCalendar.adding(2, to: day), 20))
        plan.settings.start.hour = 22
        plan.settings.endMinute = 3 * 60
        plan.settings.hours = 2
        var xatm = VirdPlan(mode: .xatm, started: day, settings: plan.settings)
        let night = VirdNotifications.requests(for: xatm, now: time(day, 21), limit: 4, prayerTime: fixed)
        precondition(triggers(night).map { $0.dateComponents.hour! } == [22, 0, 2, 22])
        precondition(triggers(night).map { $0.dateComponents.day! } == [25, 26, 26, 26])
        precondition(VirdNotificationResponse(userInfo: night[1].content.userInfo)!.pages == xatm.assignment(on: tomorrow))
        let overdue = VirdNotificationResponse(userInfo: night[0].content.userInfo)!
        precondition(overdue.matches(xatm, at: tomorrow))
        precondition(xatm.complete(overdue.pages, on: tomorrow) && !overdue.matches(xatm, at: tomorrow))
        xatm.settings.start.timeKind = .prayer
        xatm.settings.start.prayer = "Bomdod"
        xatm.settings.start.offsetMinutes = 15
        xatm.settings.hours = 0
        xatm.settings.soundEnabled = false
        let prayer = VirdNotifications.requests(for: xatm, now: time(day, 10), limit: 2) { name, date in
            guard name == "Bomdod", date != tomorrow else { return nil }
            return time(date, 5, 20)
        }
        precondition(triggers(prayer).map { $0.dateComponents.day! } == [27, 28])
        precondition(triggers(prayer).allSatisfy { !$0.repeats && $0.dateComponents.hour == 5 && $0.dateComponents.minute == 35 })
        precondition(prayer.allSatisfy { $0.content.sound == nil })
        xatm.settings.notificationsEnabled = false
        precondition(VirdNotifications.requests(for: xatm, now: day, limit: 12, prayerTime: fixed).isEmpty)
        let budget = VirdNotificationBudget(enabled: true, menus: MenuPreferences())
        precondition(budget.prayer + budget.reminders! + budget.loans + budget.vird + 3 == 64)
        precondition(budget.vird >= 12 && budget.loans > 0)
        print("PASS: Vird notification windows, native repeats, confirmation, missed pages, prayer offsets, sound and queue capacity")
    }
}
