import Foundation

@main
struct VirdPlanChecks {
    static let start = ReminderCalendar.date("2024-01-31")!
    static func day(_ offset: Int) -> Date { ReminderCalendar.adding(offset, to: start) }

    @MainActor static func main() throws {
        for months in 1...12 {
            var plan = VirdPlan(mode: .xatm, months: months, started: start)
            let deadline = ReminderCalendar.calendar.date(byAdding: .month, value: months, to: start)!
            if months == 1 { precondition(deadline == ReminderCalendar.date("2024-02-29")) }
            var cursor = start
            var nextPage = 1
            var counts: [Int] = []
            while cursor < deadline {
                let pages = plan.assignment(on: cursor)!
                precondition(pages.lowerBound == nextPage)
                counts.append(pages.count)
                nextPage = pages.upperBound + 1
                plan.complete(pages, on: cursor)
                precondition(plan.finished(on: cursor) == pages && plan.assignment(on: cursor) == nil)
                cursor = ReminderCalendar.adding(1, to: cursor)
            }
            precondition(nextPage == 605 && counts.max()! - counts.min()! <= 1)
            precondition(plan.dailyPageCounts == counts.min()!...counts.max()!)
            precondition(plan.completedPageCount == 604)
            precondition(plan.isComplete && plan.overdue(on: deadline).isEmpty)
        }

        var xatm = VirdPlan(mode: .xatm, months: 1, started: start)
        let first = xatm.assignment(on: start)!
        let second = xatm.assignment(on: day(1))!
        let third = xatm.assignment(on: day(2))!
        precondition(xatm.assignment(on: day(-1)) == nil)
        xatm.complete(third, on: day(1))
        xatm.complete(first.lowerBound...second.upperBound, on: day(1))
        precondition(xatm.overdue(on: day(2)) == [first, second])
        xatm.complete(second, on: day(2))
        var catchUp = xatm
        precondition(catchUp.complete(first, on: day(3)) && catchUp.complete(third, on: day(3)))
        precondition(catchUp.readRanges(on: day(3)) == [first, third])
        let afterOneCompletion = xatm
        xatm.complete(second, on: day(2))
        precondition(xatm == afterOneCompletion && xatm.overdue(on: day(2)) == [first])
        precondition(xatm.finished(on: day(2)) == nil && xatm.assignment(on: day(2)) == third)
        let afterDeadline = day(40)
        let missed = xatm.overdueAssignments(on: afterDeadline)
        precondition(missed.map(\.date) == (0..<29).filter { $0 != 1 }.map(day))
        precondition(missed.map(\.pages) == xatm.overdue(on: afterDeadline))
        precondition(missed.first?.pages == first && missed.last?.pages.upperBound == 604)
        precondition(xatm == afterOneCompletion)
        precondition(xatm.assignment(on: afterDeadline) == first)
        xatm.complete(first, on: afterDeadline)
        precondition(xatm.finished(on: afterDeadline) == first && xatm.assignment(on: afterDeadline) == nil)
        precondition(xatm.overdue(on: afterDeadline).first == third && xatm.assignment(on: day(41)) == third)

        var daily = VirdPlan(mode: .daily, pagesPerDay: 200, started: start)
        precondition(daily.assignment(on: day(-1)) == nil)
        precondition(daily.assignment(on: start) == 1...200 && daily.assignment(on: day(7)) == 1...200)
        precondition(daily.overdue(on: day(7)).isEmpty)
        daily.complete(1...200, on: day(7).addingTimeInterval(86_399))
        daily.complete(201...400, on: day(7))
        daily.complete(1...200, on: day(8))
        precondition(daily.finished(on: day(7)) == 1...200 && daily.assignment(on: day(7)) == nil)
        precondition(daily.assignment(on: day(8)) == 201...400)
        daily.complete(201...400, on: day(8))
        daily.complete(401...600, on: day(9))
        precondition(daily.assignment(on: day(10)) == 601...604)
        daily.complete(601...604, on: day(10))
        precondition(daily.isComplete && daily.assignment(on: day(11)) == nil)
        precondition(daily.finished(on: day(10)) == 601...604)
        precondition(daily.completedPageCount == 604 && daily.dailyPageCounts == 4...200)

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = VirdStore(directory: directory)
        let original = VirdPlan(mode: .daily, pagesPerDay: 1, started: start)
        precondition(store.save(original))
        precondition(!store.complete(1...1, planID: UUID(), on: start))
        precondition(store.complete(1...1, planID: original.id, on: start))
        var settingsEdit = original
        settingsEdit.settings.soundEnabled = false
        precondition(store.save(settingsEdit))
        let restored = VirdStore(directory: directory)
        precondition(restored.plan == store.plan && restored.plan?.settings.soundEnabled == false)
        precondition(restored.plan?.assignment(on: day(1)) == 2...2)
        let replacement = VirdPlan(mode: .xatm, started: start)
        precondition(restored.save(replacement))
        precondition(!restored.complete(1...1, planID: original.id, on: day(1)))
        precondition(restored.plan == replacement)

        let file = directory.appendingPathComponent("vird.json")
        let invalid = Data("broken".utf8)
        try invalid.write(to: file)
        let unreadable = VirdStore(directory: directory)
        precondition(unreadable.error != nil && !unreadable.save(original))
        let preserved = try Data(contentsOf: file)
        precondition(preserved == invalid)

        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        let next = replacement.assignment(on: start)!
        precondition(!restored.complete(next, planID: replacement.id, on: start))
        precondition(restored.plan == replacement && restored.error != nil)
        var perPage = VirdPlan(pagesPerDay: 2, started: start)
        let originalFinish = perPage.estimatedFinish(on: start)
        precondition(!perPage.completePage(2, on: start) && perPage.completePage(1, on: start))
        precondition(!perPage.completePage(1, on: start) && perPage.assignment(on: start) == 2...2)
        precondition(perPage.estimatedFinish(on: start) == originalFinish)
        precondition(perPage.completePage(2, on: start) && perPage.assignment(on: start) == nil)
        precondition(perPage.additionalPage(on: start) == 3 && perPage.completePage(3, on: start))
        precondition(perPage.pagesRead(on: start) == 3 && perPage.assignment(on: day(1)) == 4...5)
        precondition(perPage.estimatedFinish(on: start) == originalFinish)
        precondition(perPage.completePage(4, on: start) && perPage.assignment(on: day(1)) == 5...6)
        precondition(perPage.readRanges(on: start) == [1...4] && perPage.readRanges(on: day(1)).isEmpty)
        let january = perPage.dailyPageCounts(inMonthOf: start)
        precondition(january.count == 31 && january.last == 4 && january.reduce(0, +) == 4)
        let february = daily.dailyPageCounts(inMonthOf: day(1))
        precondition(february.count == 29 && Array(february[6...9]) == [200, 200, 200, 4])
        precondition(february.reduce(0, +) == 604 && daily.dailyPageCounts(inMonthOf: start).allSatisfy { $0 == 0 })
        precondition(perPage.estimatedFinish(on: start) == day(300))
        var monthly = VirdPlan(mode: .xatm, months: 1, started: start)
        precondition(monthly.completePage(1, on: start) && monthly.assignment(on: start) == 2...20)
        let savedMonthly = try JSONDecoder().decode(VirdPlan.self, from: JSONEncoder().encode(monthly))
        precondition(savedMonthly.overdue(on: day(1)) == [2...20])
        try verifyPaceChanges()
        try verifyLegacyProgress()
        try verifyDailyShortfall()
        print("PASS: Vird pacing, calendar distribution, exact progress migration and durable completion")
    }

    @MainActor private static func verifyDailyShortfall() throws {
        var plan = VirdPlan(pagesPerDay: 2, started: start)
        precondition(plan.dailyShortfall(on: start) == (0, 0))
        for offset in 0..<4 {
            precondition(plan.complete(plan.assignment(on: day(offset))!, on: day(offset)))
        }
        let today = day(9)
        precondition(plan.assignment(on: today) == 9...10)
        precondition(plan.dailyShortfall(on: today) == (5, 10))
        precondition(plan.completePage(9, on: today))
        precondition(plan.dailyShortfall(on: today) == (5, 9))
        precondition(plan.assignment(on: today) == 10...10)
        precondition(plan.completePage(10, on: today) && plan.assignment(on: today) == nil)
        precondition(plan.dailyShortfall(on: today) == (4, 8))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = VirdStore(directory: directory)
        precondition(store.save(plan))
        precondition(store.updatePlan(id: plan.id, pagesPerDay: 4, settings: plan.settings, on: today))
        let edited = VirdStore(directory: directory).plan!
        precondition(edited.dailyShortfall(on: today) == (2, 8))
        precondition(edited.dailyShortfall(on: day(10)) == (3, 12))
        precondition(edited.dailyShortfall(on: day(999)).pages == 594)
        for page in 11...18 { precondition(plan.completePage(page, on: today)) }
        precondition(plan.dailyShortfall(on: today) == (0, 0))
    }

    @MainActor private static func verifyPaceChanges() throws {
        precondition(VirdPlan.daysToRead(604, at: 20) == 31)
        precondition(VirdPlan.daysToRead(600, at: 20) == 30)
        precondition(VirdPlan.daysToRead(0, at: 1) == 0)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = VirdStore(directory: directory)
        let plan = VirdPlan(pagesPerDay: 20, started: start)
        precondition(plan.assignment(on: day(9)) == 1...20)
        precondition(store.save(plan))
        precondition(store.complete(1...20, planID: plan.id, on: day(9)))
        precondition(!store.updatePlan(id: UUID(), pagesPerDay: 12, settings: plan.settings))
        precondition(!store.updatePlan(id: plan.id, pagesPerDay: 0, settings: plan.settings))
        precondition(store.updatePlan(id: plan.id, pagesPerDay: 12, settings: plan.settings))
        let edited = store.plan!
        precondition(edited.id == plan.id && edited.completedPageCount == 20)
        precondition(edited.finished(on: day(9)) == 1...20 && edited.assignment(on: day(9)) == nil)
        precondition(edited.assignment(on: day(10)) == 21...32 && edited.remainingReadingDays(at: 12) == 49)
        precondition(!store.complete(21...40, planID: plan.id, on: day(10)))
        precondition(store.complete(21...32, planID: plan.id, on: day(10)))
        precondition(store.updatePlan(id: plan.id, pagesPerDay: 604, settings: plan.settings))
        let reloaded = VirdStore(directory: directory)
        precondition(reloaded.plan?.assignment(on: day(11)) == 33...604)
        precondition(reloaded.plan?.finished(on: day(10)) == 21...32)
        precondition(reloaded.complete(33...604, planID: plan.id, on: day(11)))
        precondition(reloaded.plan?.completedPageCount == 604 && reloaded.plan?.isComplete == true)
        precondition(reloaded.plan?.remainingReadingDays(at: 604) == 0)
    }

    @MainActor private static func verifyLegacyProgress() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("vird.json")

        // Indices are the previous app's JSON representation. This calendar plan
        // read the second assignment only, leaving a hole in front of it.
        let legacy = VirdPlan(mode: .xatm, months: 1, started: start)
        let first = legacy.assignment(on: start)!
        let second = legacy.assignment(on: day(1))!
        let third = legacy.assignment(on: day(2))!
        func install(_ plan: VirdPlan, completions: [String: Int]) throws {
            let data = try JSONEncoder().encode(plan)
            var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            json.removeValue(forKey: "readings")
            json["completions"] = completions
            try JSONSerialization.data(withJSONObject: json).write(to: file)
        }
        try install(legacy, completions: ["1": 1])
        let store = VirdStore(directory: directory)
        let restored = store.plan!
        let pace = restored.editablePagesPerDay
        precondition(restored.completedPageCount == second.count && restored.finished(on: day(1)) == second)
        precondition(restored.overdue(on: day(2)) == [first] && restored.assignment(on: day(2)) == third)
        precondition(restored.remainingReadingDays(at: pace) == 28)
        var settings = restored.settings
        settings.soundEnabled.toggle()
        precondition(store.updatePlan(id: restored.id, pagesPerDay: pace, settings: settings))
        precondition(store.plan?.mode == .xatm && store.plan?.settings == settings)
        precondition(store.plan?.assignment(on: day(2)) == third)

        let newPace = 604
        precondition(store.plan?.remainingReadingDays(at: newPace) == 2)
        precondition(store.updatePlan(id: restored.id, pagesPerDay: newPace, settings: settings))
        precondition(store.plan?.assignment(on: day(1)) == nil && store.plan?.finished(on: day(1)) == second)
        precondition(store.plan?.assignment(on: day(2)) == first)
        precondition(!store.complete(third, planID: restored.id, on: day(2)))
        precondition(store.complete(first, planID: restored.id, on: day(2)))
        let again = VirdStore(directory: directory)
        let last = (second.upperBound + 1)...604
        precondition(again.plan?.assignment(on: day(3)) == last)
        precondition(again.complete(last, planID: restored.id, on: day(3)))
        precondition(again.plan?.isComplete == true && again.plan?.completedPageCount == 604)

        let daily = VirdPlan(mode: .daily, pagesPerDay: 3, started: start)
        try install(daily, completions: ["0": 4, "1": 8])
        let oldDaily = VirdStore(directory: directory)
        precondition(oldDaily.plan?.finished(on: day(8)) == 4...6)
        precondition(oldDaily.updatePlan(id: daily.id, pagesPerDay: 5, settings: settings))
        precondition(oldDaily.plan?.finished(on: day(4)) == 1...3)
        precondition(oldDaily.plan?.assignment(on: day(9)) == 7...11)
    }
}
