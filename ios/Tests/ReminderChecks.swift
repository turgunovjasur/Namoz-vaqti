import Foundation

@main struct ReminderChecks {
    static func checkDisplayRefreshBoundaries() {
        let empty = ReminderDaySchedule(events: [], unresolved: [])
        let minute = date("2026-11-13T14:30:00")
        for second in [1, 17, 59] {
            let now = date("2026-11-13T14:29:00").addingTimeInterval(Double(second))
            precondition(empty.nextDisplayUpdate(after: now) == minute,
                         "An unchanged minute must not cause per-second redraws")
        }
        precondition(empty.nextDisplayUpdate(after: minute) == date("2026-11-13T14:31:00"),
                     "A boundary must advance, never immediately repeat")
        precondition(empty.nextDisplayUpdate(after: date("2026-11-13T23:59:42")) == date("2026-11-14T00:00:00"),
                     "The displayed day must roll over at midnight")

        var item = PersonalReminder(title: "Vaqt chegarasi", startDate: minute)
        item.hour = 14; item.minute = 30
        var state = ReminderState(); state.items = [item]
        let schedule = ReminderSchedule.day(state: state, on: minute)
        let tick = schedule.nextDisplayUpdate(after: date("2026-11-13T14:29:59"))
        precondition(tick == minute && schedule.upcoming(at: tick).isEmpty && schedule.elapsed(at: tick).count == 1,
                     "The reminder moves to elapsed exactly when due")

        // Legacy snoozes may carry seconds; minute alignment must not delay them.
        item.snoozes = ["2026-11-13": date("2026-11-13T14:30:25")]
        state.items = [item]
        let snoozed = ReminderSchedule.day(state: state, on: minute)
        precondition(snoozed.nextDisplayUpdate(after: date("2026-11-13T14:30:03")) == date("2026-11-13T14:30:25"))
        precondition(snoozed.nextDisplayUpdate(after: date("2026-11-13T14:28:40")) == date("2026-11-13T14:29:00"))
        precondition(snoozed.nextDisplayUpdate(after: date("2026-11-13T14:29:00")) == date("2026-11-13T14:29:25"),
                     "A non-aligned countdown must update at its own minute boundary")
        precondition(snoozed.nextDisplayUpdate(after: date("2026-11-13T14:29:00"), showsCountdown: false) == minute,
                     "The date browser has no countdown to redraw")
        precondition(snoozed.nextDisplayUpdate(after: date("2026-11-13T14:30:25")) == date("2026-11-13T14:31:00"))

        var current = date("2026-11-13T14:00:00")
        let end = date("2026-11-13T15:00:00")
        var wakeups = 0
        while current < end {
            current = schedule.nextDisplayUpdate(after: current)
            wakeups += 1
        }
        precondition(wakeups == 60, "A normal hour should have 60 clock updates, not 3600")
        print("PASS: display minute/due/countdown boundaries, midnight and bounded refresh cadence")
    }
    static func checkRefreshIdentity() throws {
        let day = date("2026-11-13T08:00:00")
        var item = PersonalReminder(title: "Bir xil eslatma", startDate: day)
        item.weekdays = [2, 4, 6]
        item.selectedDates = ["2026-11-13", "2026-11-20"]
        item.snoozes = ["2026-11-13": day, "2026-11-20": day]
        let baseline = ReminderRefreshKey(active: true, enabled: true, regionID: "Toshkent",
                                          preferences: Data(), items: [item], browsingDay: nil)
        // Loading semantically identical data must not restart the refresh task,
        // regardless of JSON object order or Set/Dictionary allocation.
        for _ in 0..<100 {
            let decoded = try JSONDecoder().decode([PersonalReminder].self, from: JSONEncoder().encode([item]))
            var restored = baseline; restored.items = decoded
            precondition(restored == baseline, "Unchanged reminders must keep the running task")
        }
        var edited = baseline; edited.items[0].minute += 1
        precondition(edited != baseline, "Schedule edits must restart the refresh task")
        edited = baseline; edited.active = false
        precondition(edited != baseline)
        edited = baseline; edited.enabled = false
        precondition(edited != baseline)
        edited = baseline; edited.regionID = "Samarqand"
        precondition(edited != baseline)
        edited = baseline; edited.preferences = Data([1])
        precondition(edited != baseline)
        edited = baseline; edited.browsingDay = "2026-12-01"
        precondition(edited != baseline)
        edited = baseline; edited.clockRevision += 1
        precondition(edited != baseline, "System clock changes must reschedule pending deadlines")
    }
    static func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text + "+05:00")! }
    @MainActor static func main() throws {
        checkSharedPlan()
        checkDisplayRefreshBoundaries()
        checkMaintenanceBoundaries()
        try checkRefreshIdentity()
        checkWhenSelection()
        checkDayBrowser()
        let now = date("2026-11-13T08:00:00")
        precondition(ReminderSchedule.notificationCapacity(otherCount: 63, unknownCount: 0) == 1)
        precondition(ReminderSchedule.notificationCapacity(otherCount: 43, unknownCount: 0) == 20)
        precondition(ReminderSchedule.notificationCapacity(otherCount: 50, unknownCount: 7) == 13)
        var item = PersonalReminder(title: "Kitob o‘qish", startDate: now)
        precondition(item.repeatRule == .once)
        var multiple = item
        multiple.id = UUID()
        multiple.repeatRule = .dates
        multiple.selectedDates = ["2026-11-12", "2026-11-13", "2026-12-25"]
        var multipleState = ReminderState(); multipleState.items = [multiple]
        precondition(ReminderSchedule.plan(state: multipleState, now: now).notifications.map { ReminderCalendar.key($0.day) } == ["2026-11-12", "2026-11-13", "2026-12-25"], "Explicit dates include overdue and far future dates")
        let legacyData = try JSONEncoder().encode(item)
        var legacy = try JSONSerialization.jsonObject(with: legacyData) as! [String: Any]
        legacy.removeValue(forKey: "selectedDates"); legacy["notifications"] = false
        let migrated = try JSONDecoder().decode(PersonalReminder.self, from: JSONSerialization.data(withJSONObject: legacy))
        precondition(migrated.selectedDates == nil && migrated.id == item.id)
        item.hour = 14; item.minute = 30
        var state = ReminderState()
        state.items = [item]
        var events = ReminderSchedule.plan(state: state, now: now).notifications
        precondition(events.count == 1 && events[0].due == date("2026-11-13T14:30:00"))
        item.repeatRule = .daily; state.items = [item]
        events = ReminderSchedule.plan(state: state, now: now, days: 8).notifications
        precondition(events.count == 8)
        item.repeatRule = .weekdays; item.weekdays = [2, 4, 6]; state.items = [item]
        events = ReminderSchedule.plan(state: state, now: now, days: 8).notifications
        precondition(events.map { ReminderCalendar.key($0.day) } == ["2026-11-13", "2026-11-16", "2026-11-18", "2026-11-20"])
        item.repeatRule = .weekly; state.items = [item]
        precondition(ReminderSchedule.plan(state: state, now: now, days: 8).notifications.count == 2)
        let originalStart = item.startDate
        item.startDate = date("2027-03-01T08:00:00"); state.items = [item]
        precondition(!ReminderSchedule.plan(state: state, now: now).notifications.isEmpty, "Far future recurring reminders remain visible")
        item.startDate = originalStart
        var monthEnd = item; monthEnd.repeatRule = .daily; monthEnd.timeKind = .prayer
        let january = date("2027-01-31T12:00:00")
        let months = ReminderSchedule.prayerMonths(items: [monthEnd], now: january).map { String(ReminderCalendar.key($0).prefix(7)) }
        precondition(months == ["2027-01", "2027-02", "2027-03"], "Never skip a short month")
        let february = date("2027-02-01T00:15:00")
        precondition(ReminderSchedule.prayerMonths(items: [monthEnd], now: february).contains { ReminderCalendar.key($0).hasPrefix("2027-01") }, "Yesterday's prayer can cross midnight")
        item.timeKind = .prayer; item.prayer = "Xufton"; item.offsetMinutes = 120
        state.items = [item]
        precondition(ReminderSchedule.plan(state: state, now: now).notifications.isEmpty, "No fabricated prayer times")
        let resolver: ReminderSchedule.PrayerResolver = { _, day in ReminderCalendar.calendar.date(bySettingHour: 23, minute: 0, second: 0, of: day) }
        let prayerEvents = ReminderSchedule.plan(state: state, now: now, days: 1, prayerTime: resolver).notifications
        precondition(prayerEvents.first?.due == date("2026-11-14T01:00:00"), "Offsets cross midnight")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        item.timeKind = .fixed; item.repeatRule = .daily
        // An existing installation can contain both a completed occurrence and
        // a snoozed occurrence even though the current editor no longer writes them.
        let firstDay = ReminderCalendar.start(now)
        let key = ReminderCalendar.key(firstDay)
        var legacyState = ReminderState()
        legacyState.items = [item]
        legacyState.items[0].snoozes[key] = now.addingTimeInterval(600)
        let snoozed = ReminderSchedule.plan(state: legacyState, now: now).notifications[0]
        precondition(snoozed.due == now.addingTimeInterval(600))
        legacyState.history = [.init(id: snoozed.id, reminderID: item.id, title: item.title,
                                     due: snoozed.due, completedAt: now)]
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let encoded = try JSONEncoder().encode(legacyState)
        var legacyJSON = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        legacyJSON.removeValue(forKey: "lists")
        try JSONSerialization.data(withJSONObject: legacyJSON).write(to: root.appendingPathComponent("reminders.json"))
        let store = ReminderStore(directory: root)
        precondition(store.state == legacyState)
        precondition(ReminderSchedule.plan(state: store.state, now: now).notifications[0].day == ReminderCalendar.adding(1, to: firstDay))
        let reloaded = ReminderStore(directory: root)
        precondition(reloaded.state == store.state)
        var dailyWithManualDates = store.state.items[0]
        dailyWithManualDates.selectedDates = ["2026-11-20"]
        precondition(store.save(dailyWithManualDates))
        precondition(ReminderStore(directory: root).state.items[0] == dailyWithManualDates)
        precondition(ReminderSchedule.plan(state: store.state, now: now).notifications[0].day == ReminderCalendar.adding(1, to: firstDay))
        var invalid = item; invalid.title = "   "
        precondition(!store.save(invalid) && store.state.items[0].title == item.title)
        invalid = item; invalid.repeatRule = .weekdays; invalid.weekdays = []
        precondition(!store.save(invalid))
        invalid = item; invalid.repeatRule = .dates; invalid.selectedDates = []
        precondition(!store.save(invalid))
        invalid.selectedDates = ["2026-02-30"]
        precondition(!store.save(invalid))
        precondition(store.save(multiple))
        precondition(ReminderStore(directory: root).state.items.contains { $0.selectedDates == multiple.selectedDates })
        precondition(store.delete(multiple.id))
        precondition(store.delete(item.id) && store.state.items.isEmpty && store.state.history.count == 1)
        let listID = UUID()
        precondition(store.saveList(id: listID, name: "Bozor", products: [ChecklistProduct(name: " Sut ")], reminder: nil))
        precondition(store.state.items.isEmpty)
        let milk = store.state.checklist(listID)!.products[0]
        precondition(milk.name == "Sut")
        precondition(store.saveList(id: listID, name: "Bozor", products: [milk], reminder: .newDraft(now: now)))
        precondition(store.state.items.first?.id == listID)
        precondition(ReminderSchedule.day(state: store.state, on: now).events.first?.reminder.title == "Bozor")
        precondition(store.updateProducts(in: listID) { $0[0].isChecked.toggle() })
        precondition(ReminderStore(directory: root).state.checklist(listID)?.progress == "1/1 olindi")
        precondition(store.saveList(id: listID, name: "Xarid", products: [ChecklistProduct(id: milk.id, name: "Qatiq"), ChecklistProduct(name: " ")], reminder: nil))
        precondition(store.state.items.isEmpty && store.state.checklist(listID)?.products.first?.isChecked == true)
        precondition(store.state.checklist(listID)?.products.map(\.name) == ["Qatiq"])
        precondition(store.deleteList(listID) && store.state.lists.isEmpty)
        print("PASS: legacy state, optional list schedule, product persistence and removal")
        let oldState = store.state
        try FileManager.default.removeItem(at: root)
        try Data("not a directory".utf8).write(to: root)
        precondition(!store.save(item) && store.state == oldState, "Failed write must not mutate in-memory state")
        try FileManager.default.removeItem(at: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("reminders.json")
        try Data("broken".utf8).write(to: file)
        let corrupt = ReminderStore(directory: root)
        precondition(!corrupt.isAvailable && !corrupt.save(item))
        let preserved = try String(contentsOf: file, encoding: .utf8)
        precondition(preserved == "broken")
        print("PASS: reminder recurrence, prayer midnight/missing schedule, snooze, completion, persistence, validation and corrupt-file protection")
    }

    static func checkSharedPlan() {
        let now = date("2026-11-13T08:00:00")
        var item = PersonalReminder(title: "Namoz", startDate: now)
        item.timeKind = .prayer
        item.repeatRule = .daily
        var state = ReminderState()
        state.items = [item]
        var calls: [Date: Int] = [:]
        let resolve: ReminderSchedule.PrayerResolver = { _, day in
            calls[day, default: 0] += 1
            return day.addingTimeInterval(12 * 3600)
        }
        let plan = ReminderSchedule.plan(state: state, now: now, prayerTime: resolve)
        let events = plan.notifications
        let widget = plan.widget
        precondition(events.count == 60 && widget.count == 75)
        precondition(calls.values.max() == 1, "Each prayer occurrence must be resolved only once per plan")
    }

    static func checkMaintenanceBoundaries() {
        let now = date("2026-11-13T08:00:00")
        precondition(ReminderSchedule.nextMaintenance(after: now, events: [], hasPrayerReminders: false, missingPrayerTimes: false) == date("2026-11-14T00:00:00"),
                     "An empty reminder queue needs no minute polling")
        precondition(ReminderSchedule.nextMaintenance(after: now, events: [], hasPrayerReminders: true, missingPrayerTimes: false) == date("2026-11-13T09:00:00"),
                     "Cached prayer data uses its hourly freshness interval")
        precondition(ReminderSchedule.nextMaintenance(after: now, events: [], hasPrayerReminders: true, missingPrayerTimes: true) == date("2026-11-13T08:01:00"),
                     "Missing prayer data keeps the existing short retry")
        let item = PersonalReminder(title: "Tez orada", startDate: now)
        let events = [ReminderOccurrence(reminder: item, day: now, due: now.addingTimeInterval(-1)),
                      ReminderOccurrence(reminder: item, day: now, due: now.addingTimeInterval(25))]
        precondition(ReminderSchedule.nextMaintenance(after: now, events: events, hasPrayerReminders: true, missingPrayerTimes: false) == now.addingTimeInterval(25),
                     "The next due event must refill notifications/update snapshots before the cache timer")
        precondition(ReminderSchedule.nextMaintenance(after: date("2026-11-13T23:59:30"), events: [], hasPrayerReminders: true, missingPrayerTimes: false) == date("2026-11-14T00:00:00"))
        print("PASS: event-driven reminder maintenance, hourly cache, missing-data retry and midnight")
    }

    static func checkWhenSelection() {
        let now = date("2026-11-13T23:30:00")
        var item = PersonalReminder.newDraft(now: now)
        precondition(ReminderCalendar.key(item.startDate) == "2026-11-13" && item.repeatRule == .once,
                     "A late-night new reminder must still default to today")
        precondition(item.hour == 23 && item.minute == 59, "Suggested time stays within today's date")
        precondition(item.whenTitle(now: now) == "Bugun")
        let lastMinute = date("2026-11-13T23:59:25")
        var expired = PersonalReminder.newDraft(now: lastMinute)
        precondition(expired.hasElapsedOnce(at: lastMinute), "The editor must confirm an elapsed default before saving")
        expired.startDate = ReminderCalendar.adding(1, to: ReminderCalendar.start(lastMinute))
        precondition(!expired.hasElapsedOnce(at: lastMinute))
        item.title = "Keep me"; item.hour = 17; item.minute = 15
        item.startDate = date("2026-12-01T00:00:00")
        item.selectSchedule(.daily, now: now)
        precondition(ReminderCalendar.key(item.startDate) == "2026-11-13" && item.whenTitle(now: now) == "Har kuni")
        precondition(item.title == "Keep me" && item.hour == 17 && item.minute == 15)
        item.selectSchedule(.weekly, now: now)
        precondition(item.occurs(on: date("2026-11-20T00:00:00")))
        precondition(!item.occurs(on: date("2026-11-19T00:00:00")))
        item.startDate = date("2026-11-09T00:00:00")
        item.selectSchedule(.weekly, now: now)
        precondition(ReminderCalendar.key(item.startDate) == "2026-11-09", "Re-selecting an existing weekly schedule must preserve its weekday")
        item.selectSchedule(.weekdays, now: now)
        precondition(item.weekdays == [6] && ReminderCalendar.key(item.startDate) == "2026-11-13")
        item.weekdays = [2, 4, 6]
        precondition(item.whenTitle(now: now) == "Haftada 3 kun", "Use a short heading above the selected weekdays")
        precondition(item.whenSubtitle(now: now) == "Du, Ch, Ju kunlari")
        item.weekdays = [6, 3, 2]
        precondition(item.whenSubtitle(now: now) == "Du, Se, Ju kunlari", "Weekdays follow calendar order, not Set order")
        item.weekdays = [2]
        precondition(item.whenTitle(now: now) == "Har dushanba" && item.whenSubtitle(now: now) == "Du kuni")
        item.weekdays = [1, 2, 3, 4, 5, 6, 7]
        precondition(item.whenTitle(now: now) == "Har kuni")
        precondition(item.whenSubtitle(now: now) == "Du, Se, Ch, Pa, Ju, Sh, Ya kunlari")
        item.repeatRule = .weekly; item.startDate = date("2026-11-09T00:00:00")
        precondition(item.whenTitle(now: now) == "Har dushanba" && item.whenSubtitle(now: now) == "Du kuni",
                     "Legacy weekly summaries retain the original weekday")
        item.selectSchedule(.once, now: now)
        precondition(item.whenTitle(now: now) == "Bugun" && item.selectedDates == nil)
        item.startDate = date("2026-11-16T00:00:00")
        item.selectSchedule(.dates, now: now)
        precondition(item.selectedDates == ["2026-11-16"], "Carry an explicitly chosen date into multiple dates")
        item.selectedDates?.insert("2026-11-18")
        precondition(item.whenTitle(now: now) == "2 ta sana")
        precondition(item.whenSubtitle(now: now) == "16, 18-noyabr")
        item.selectedDates = ["2026-11-12", "2026-11-03", "2026-11-04"]
        precondition(item.whenTitle(now: now) == "3 ta sana" && item.whenSubtitle(now: now) == "3, 4, 12-noyabr")
        item.selectedDates = ["2026-12-03", "2026-11-28"]
        precondition(item.whenSubtitle(now: now) == "28-noyabr, 3-dekabr")
        item.selectedDates = ["2027-01-03", "2026-12-28"]
        precondition(item.whenSubtitle(now: now) == "28-dekabr 2026, 3-yanvar 2027", "Different years are unambiguous")
        print("PASS: unified Qachon today default, midnight, recurrence anchors, summaries and schedule transitions")
    }

    static func checkDayBrowser() {
        let now = date("2026-11-13T14:30:00")
        var work = PersonalReminder(title: "Work", startDate: date("2026-11-01T00:00:00"))
        work.hour = 17; work.repeatRule = .weekdays; work.weekdays = [2, 3, 4, 5, 6]
        var morning = work; morning.id = UUID(); morning.hour = 8
        var noon = work; noon.id = UUID(); noon.hour = 12
        var exact = work; exact.id = UUID(); exact.hour = 14; exact.minute = 30
        var yesterday = work; yesterday.id = UUID(); yesterday.repeatRule = .once
        yesterday.startDate = date("2026-11-12T00:00:00")
        var state = ReminderState(); state.items = [work, morning, yesterday, exact, noon]
        state.history = [.init(id: morning.id.uuidString + ".2026-11-13", reminderID: morning.id,
                               title: morning.title, due: date("2026-11-13T08:00:00"), completedAt: now)]
        let today = ReminderSchedule.day(state: state, on: now)
        precondition(today.events.map { ReminderCalendar.time($0.due) } == ["08:00", "12:00", "14:30", "17:00"], "Only today's effective occurrences, including legacy completed ones")
        precondition(today.upcoming(at: now).map { $0.reminder.id } == [work.id])
        precondition(today.elapsed(at: now).map { $0.reminder.id } == [exact.id, noon.id, morning.id], "Elapsed newest first, due-now already elapsed")
        precondition(ReminderSchedule.day(state: state, on: date("2026-11-14T00:00:00")).events.isEmpty, "Midnight and weekends do not retain yesterday")
        precondition(ReminderSchedule.day(state: state, on: date("2026-11-16T00:00:00")).events.count == 4, "Next weekday appears despite today's pending recurrence")
        precondition(ReminderSchedule.day(state: state, on: date("2026-11-09T00:00:00")).events.count == 4, "Historical recurrence is visible")
        precondition(ReminderSchedule.day(state: state, on: date("2027-03-01T00:00:00")).events.count == 4, "Browse outside notification horizon")
        precondition(ReminderSchedule.day(state: state, on: date("2026-10-30T00:00:00")).events.isEmpty, "Never show recurrence before start date")
        work.snoozes = ["2026-11-13": date("2026-11-14T09:00:00")]
        state.items = [work]
        precondition(ReminderSchedule.day(state: state, on: now).events.isEmpty)
        precondition(ReminderSchedule.day(state: state, on: date("2026-11-14T00:00:00")).events.first?.due == date("2026-11-14T09:00:00"), "Legacy snooze moves the effective day")
        work.snoozes = [:]; work.repeatRule = .dates; work.selectedDates = ["2026-11-09", "2027-03-01"]
        state.items = [work]
        precondition(ReminderSchedule.day(state: state, on: now).events.isEmpty)
        precondition(ReminderSchedule.day(state: state, on: date("2027-03-01T00:00:00")).events.count == 1)
        work.repeatRule = .daily; work.timeKind = .prayer; work.offsetMinutes = 120; state.items = [work]
        let absent = ReminderSchedule.day(state: state, on: now)
        precondition(absent.events.isEmpty && absent.unresolved.map(\.id) == [work.id])
        let late: ReminderSchedule.PrayerResolver = { _, day in ReminderCalendar.calendar.date(bySettingHour: 23, minute: 0, second: 0, of: day) }
        let crossing = ReminderSchedule.day(state: state, on: now, prayerTime: late)
        precondition(crossing.events.count == 1 && crossing.events[0].due == date("2026-11-13T01:00:00"))
        precondition(ReminderCalendar.key(crossing.events[0].day) == "2026-11-12")
        work.offsetMinutes = -120; state.items = [work]
        let early: ReminderSchedule.PrayerResolver = { _, day in ReminderCalendar.calendar.date(bySettingHour: 1, minute: 0, second: 0, of: day) }
        let previous = ReminderSchedule.day(state: state, on: now, prayerTime: early)
        precondition(previous.events.count == 1 && previous.events[0].due == date("2026-11-13T23:00:00"))
        precondition(ReminderCalendar.key(previous.events[0].day) == "2026-11-14")
        work.repeatRule = .once; work.startDate = date("2026-11-12T00:00:00")
        work.offsetMinutes = 180; state.items = [work]
        precondition(ReminderSchedule.day(state: state, on: now).unresolved.map(\.id) == [work.id],
                     "A missing prior-day prayer may cross midnight into the selected day")
        work.startDate = date("2026-11-14T00:00:00"); work.offsetMinutes = -120; state.items = [work]
        precondition(ReminderSchedule.day(state: state, on: now).unresolved.map(\.id) == [work.id],
                     "A missing next-day prayer may cross backward into the selected day")
        work.offsetMinutes = 120; state.items = [work]
        precondition(ReminderSchedule.day(state: state, on: now).unresolved.isEmpty,
                     "A next-day positive offset cannot belong to this day")
        print("PASS: date browser recurrence, history compatibility, ordering, midnight, explicit dates, snoozes and prayer offsets")
    }
}
