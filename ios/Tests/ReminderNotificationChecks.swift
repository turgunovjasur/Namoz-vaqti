import Foundation
import UserNotifications

@main struct ReminderNotificationChecks {
    static func main() {
        let now = Date()
        var item = PersonalReminder(title: "Kitob o‘qish", startDate: now)
        item.note = "20 daqiqa mutolaa"
        let event = ReminderOccurrence(reminder: item, day: ReminderCalendar.start(now), due: now.addingTimeInterval(600))
        let request = ReminderNotifications.request(event, sound: true)
        precondition(request.identifier == "eslatma." + event.id)
        precondition(request.content.title == item.title && request.content.body == item.note)
        precondition(request.content.sound != nil)
        precondition(request.content.userInfo["reminderID"] as? String == item.id.uuidString)
        precondition(request.content.userInfo["reminderDay"] as? String == ReminderCalendar.key(now))
        precondition(request.content.categoryIdentifier == "PERSONAL_REMINDER")
        let trigger = request.trigger as! UNCalendarNotificationTrigger
        precondition(!trigger.repeats && trigger.dateComponents.timeZone?.identifier == "Asia/Tashkent")
        let snoozed = ReminderOccurrence(reminder: item, day: event.day, due: event.due.addingTimeInterval(600))
        let replacement = ReminderNotifications.request(snoozed, sound: false)
        precondition(replacement.identifier == request.identifier, "Snooze replaces rather than duplicates a request")
        precondition(replacement.content.sound == nil && replacement.trigger != request.trigger)
        print("PASS: reminder notification identity, routing, content, timezone, sound and snooze replacement")
    }
}
