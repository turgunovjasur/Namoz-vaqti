import Foundation

private struct Examples: Decodable {
    struct Day: Decodable { let instant, localDay, prayerDay, period: String }
    struct Amount: Decodable { let som: String; let tiyin: Int64? }
    struct Recurrence: Decodable {
        struct Day: Decodable { let date: String; let occurs: Bool }
        let start: String
        let weekdays: Set<Int>
        let days: [Day]
    }
    let timezone: String
    let dates: [Day]
    let amounts: [Amount]
    let recurrence: Recurrence
}

@main struct SharedRuleChecks {
    static func main() throws {
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let examples = try JSONDecoder().decode(Examples.self, from: Data(contentsOf: url))
        precondition(ReminderCalendar.calendar.timeZone.identifier == examples.timezone)
        precondition(PrayerClock.calendar.timeZone.identifier == examples.timezone)
        for day in examples.dates {
            let instant = ISO8601DateFormatter().date(from: day.instant)!
            precondition(ReminderCalendar.key(instant) == day.localDay)
            precondition(PrayerClock.day(instant) == day.prayerDay && PrayerClock.month(instant) == day.period)
        }
        for amount in examples.amounts {
            precondition((try? LedgerMoney.parse(amount.som)) == amount.tiyin)
        }
        let rule = examples.recurrence
        var reminder = PersonalReminder(title: "Sinov", startDate: ReminderCalendar.date(rule.start)!)
        reminder.repeatRule = .weekdays
        reminder.weekdays = rule.weekdays
        for day in rule.days {
            precondition(reminder.occurs(on: ReminderCalendar.date(day.date)!) == day.occurs)
        }
        print("PASS: shared mobile examples for dates, money and recurrence")
    }
}
