import XCTest

final class ReminderUITests: XCTestCase {
    func testKeyboardTransitionsKeepReminderDraft() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Eslatmalar"].tap()
        app.buttons["reminders.add"].tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.keys.firstMatch.waitForExistence(timeout: 5))
        app.typeText("Sinov\n")
        app.typeText("Izoh")
        let note = app.descendants(matching: .any).matching(identifier: "reminders.note").firstMatch
        XCTAssertEqual(note.value as? String, "Izoh")
        app.buttons["reminders.dismissKeyboard"].tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 3))
        for id in ["reminders.when", "reminders.time"] {
            note.tap()
            XCTAssertTrue(keyboard.keys.firstMatch.waitForExistence(timeout: 3))
            app.buttons[id].tap()
            XCTAssertTrue(app.buttons["reminders.picker.close"].waitForExistence(timeout: 5))
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 3))
            app.buttons["reminders.picker.close"].tap()
            XCTAssertTrue(note.waitForExistence(timeout: 3))
            XCTAssertFalse(keyboard.exists)
            XCTAssertEqual(note.value as? String, "Izoh")
        }
    }

    func testPastTimeCanBeMovedToTomorrow() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Eslatmalar"].tap()
        app.buttons["reminders.add"].tap()
        let name = "Ertaga " + String(UUID().uuidString.prefix(6))
        let title = app.textFields["reminders.title"]
        title.tap()
        title.typeText(name)
        app.swipeUp()
        app.buttons["reminders.time"].tap()
        for wheel in app.pickerWheels.allElementsBoundByIndex {
            wheel.adjust(toPickerWheelValue: "00")
        }
        app.buttons["reminders.picker.select"].tap()
        app.buttons["reminders.save"].tap()
        let confirm = app.alerts["Bu vaqt o‘tgan"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.buttons["Ertaga eslatish"].tap()
        let browse = app.buttons["reminders.browse"]
        XCTAssertTrue(browse.waitForExistence(timeout: 8))
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                                                   "reminders.row.", name)).firstMatch
        XCTAssertFalse(row.exists)
        browse.tap()
        app.buttons["reminders.browse.next"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("00:00"))
        row.tap()
        app.buttons["reminders.delete"].tap()
        app.sheets.buttons["O‘chirish"].tap()
        XCTAssertFalse(row.exists)
    }

    func testLiveDueBoundaryAndBackgroundResume() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["Eslatmalar"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Eslatmalar"].tap()
        let testTitle = "Vaqt sinovi " + String(UUID().uuidString.prefix(4))
        app.buttons["reminders.add"].tap()
        let title = app.textFields["reminders.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText(testTitle)
        app.swipeUp()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tashkent")!
        let due = calendar.dateInterval(of: .minute, for: Date())!.start.addingTimeInterval(120)
        guard calendar.isDate(due, inSameDayAs: Date()) else {
            app.buttons["reminders.editor.close"].tap()
            throw XCTSkip("Live today-only fixture requires two minutes before midnight; midnight is covered by model checks")
        }
        app.buttons["reminders.time"].tap()
        XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: String(format: "%02d", calendar.component(.hour, from: due)))
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: String(format: "%02d", calendar.component(.minute, from: due)))
        app.buttons["reminders.picker.select"].tap()
        app.buttons["reminders.save"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "reminders.row.", testTitle)).firstMatch
        addTeardownBlock {
            app.activate()
            if row.waitForExistence(timeout: 5) {
                if !row.isHittable { app.swipeUp() }
                row.tap(); app.buttons["reminders.delete"].tap()
                app.sheets.buttons["O‘chirish"].tap()
            }
        }
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Saving must update the list immediately")
        let formatter = DateFormatter()
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "HH:mm"
        XCTAssertTrue(row.label.contains(formatter.string(from: due)), "Saved reminder has unexpected time: \(row.label)")
        let clock = app.staticTexts["reminders.now"]
        XCTAssertGreaterThan(due.timeIntervalSinceNow, 5, "Fixture must still be in the future")
        XCTAssertLessThan(row.frame.maxY, clock.frame.minY, "Upcoming reminder is above the current-time divider")
        let elapsed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            row.frame.minY > clock.frame.maxY
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [elapsed], timeout: due.timeIntervalSinceNow + 8), .completed,
                       "Expected row below divider after \(formatter.string(from: due)). \(row.label) \(row.frame), \(clock.label) \(clock.frame)")
        XCTAssertEqual(clock.label, "Hozir " + formatter.string(from: Date()))
        capture(app, "Reminder-live-due-boundary")

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        let pause = expectation(description: "Background across a minute boundary")
        DispatchQueue.main.asyncAfter(deadline: .now() + 65) { pause.fulfill() }
        wait(for: [pause], timeout: 70)
        app.activate()
        XCTAssertTrue(clock.waitForExistence(timeout: 10))
        let resumed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            clock.label == "Hozir " + formatter.string(from: Date())
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [resumed], timeout: 5), .completed,
                       "Resume must immediately refresh the stopped clock")
    }

    func testCardDateSummaryInTodayAndBrowser() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launch()
        let testTitle = "Karta sinovi " + String(UUID().uuidString.prefix(4))
        XCTAssertTrue(app.tabBars.buttons["Eslatmalar"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Eslatmalar"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "reminders.row.", testTitle)).firstMatch
        addTeardownBlock {
            if row.waitForExistence(timeout: 5) {
                if !row.isHittable { app.swipeUp() }
                row.tap(); app.buttons["reminders.delete"].tap()
                app.sheets.buttons["O‘chirish"].tap()
                let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: row)
                XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
            }
        }
        app.buttons["reminders.add"].tap()
        let title = app.textFields["reminders.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText(testTitle)
        app.swipeUp()
        app.buttons["reminders.when"].tap(); app.buttons["reminders.when.date"].tap()
        app.swipeUp()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tashkent")!
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date())!
        let f = DateFormatter(); f.calendar = calendar; f.timeZone = calendar.timeZone; f.dateFormat = "yyyy-MM-dd"
        let day = app.buttons["reminders.day." + f.string(from: tomorrow)]
        if !day.exists { app.buttons["reminders.calendar.next"].tap() }
        day.tap(); app.buttons["reminders.picker.select"].tap()
        app.buttons["reminders.save"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture(app, "Reminder-card-dates-today")
        XCTAssertTrue(row.label.contains("2 ta sana"), "Card uses the same short schedule heading as Qachon")
        f.locale = Locale(identifier: "uz_Latn_UZ"); f.dateFormat = "MMMM"
        XCTAssertTrue(row.label.contains(f.string(from: tomorrow)), "Selected dates appear below the count")
        app.buttons["reminders.browse"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("2 ta sana"))
        capture(app, "Reminder-card-dates-browser")

    }

    func testDayBrowserLayoutAndMonthBoundary() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["Eslatmalar"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Eslatmalar"].tap()
        capture(app, "Eslatmalar-today-final")
        app.buttons["reminders.browse"].tap()
        let dateButton = app.buttons["reminders.browse.date"]
        XCTAssertTrue(dateButton.waitForExistence(timeout: 5))
        for _ in 0..<3 { app.buttons["reminders.browse.next"].tap() }
        XCTAssertTrue(dateButton.isHittable)
        XCTAssertFalse(app.navigationBars.buttons["app.settings"].exists)
        XCTAssertFalse(app.navigationBars.buttons["Eslatmalar sozlamalari"].exists)
        let headerTop = app.buttons["reminders.back"].frame.minY
        capture(app, "Eslatmalar-browser-final")
        dateButton.tap()
        app.buttons["reminders.calendar.next"].tap()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tashkent")!
        let visible = calendar.date(byAdding: .day, value: 3, to: Date())!
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: visible)!
        let month = calendar.date(from: calendar.dateComponents([.year, .month], from: nextMonth))!
        let last = calendar.date(byAdding: .day, value: -1, to: calendar.date(byAdding: .month, value: 1, to: month)!)!
        let f = DateFormatter(); f.calendar = calendar; f.timeZone = calendar.timeZone; f.dateFormat = "yyyy-MM-dd"
        app.buttons["reminders.day." + f.string(from: last)].tap()
        capture(app, "Eslatmalar-picker-final")
        app.buttons["reminders.browse.select"].tap()
        let selectedLabel = dateButton.label
        app.buttons["reminders.browse.next"].tap()
        XCTAssertNotEqual(dateButton.label, selectedLabel, "Next day crosses month/year boundary")
        app.buttons["reminders.browse.previous"].tap()
        XCTAssertEqual(dateButton.label, selectedLabel)
        XCTAssertTrue(dateButton.isHittable)
        XCTAssertEqual(app.buttons["reminders.back"].frame.minY, headerTop, accuracy: 1,
                       "Closing the calendar must preserve the header's safe-area position")
        capture(app, "Eslatmalar-after-picker")
        app.buttons["reminders.back"].tap()
        XCTAssertTrue(app.buttons["reminders.browse"].waitForExistence(timeout: 5))
    }
    func testDateTimeMultipleDatesAndDiscard() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["Eslatmalar"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Eslatmalar"].tap(); app.buttons["reminders.add"].tap()
        let title = app.textFields["reminders.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap(); title.typeText("Saqlanmaydigan sinov")
        app.swipeUp()
        XCTAssertFalse(app.switches["Bildirishnoma"].exists)
        XCTAssertTrue(app.buttons["reminders.when"].label.contains("Bugun"))
        XCTAssertFalse(app.buttons["reminders.date"].exists)
        XCTAssertFalse(app.buttons["reminders.repeat"].exists)
        capture(app, "Qachon-default")
        app.buttons["reminders.when"].tap()
        let lastOptionVisible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"),
                                                        object: app.buttons["reminders.when.weekdays"])
        XCTAssertEqual(XCTWaiter.wait(for: [lastOptionVisible], timeout: 5), .completed)
        capture(app, "Qachon-options")
        XCTAssertTrue(app.buttons["reminders.when.date"].isSelected)
        app.buttons["reminders.when.weekdays"].tap()
        app.switches["Du"].tap()
        app.buttons["reminders.when.back"].tap()
        XCTAssertTrue(app.buttons["reminders.when.date"].isSelected,
                      "Back discards an unconfirmed weekday selection")
        app.buttons["reminders.when.date"].tap()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tashkent")!
        let nextDay = calendar.date(byAdding: .day, value: 2, to: Date())!
        let otherDay = calendar.date(byAdding: .day, value: 3, to: Date())!
        let f = DateFormatter(); f.calendar = calendar; f.timeZone = calendar.timeZone; f.dateFormat = "yyyy-MM-dd"
        let nextKey = f.string(from: nextDay), otherKey = f.string(from: otherDay)
        app.buttons["reminders.day." + f.string(from: Date())].tap()
        XCTAssertTrue(app.buttons["reminders.picker.select"].exists,
                      "Calendar remains open so more than one date can be selected")
        XCTAssertFalse(app.buttons["reminders.picker.select"].isEnabled, "An empty date selection cannot be confirmed")
        let day = app.buttons["reminders.day." + nextKey]
        if !day.exists { app.buttons["reminders.calendar.next"].tap() }
        XCTAssertTrue(day.waitForExistence(timeout: 5)); day.tap()
        app.buttons["reminders.picker.select"].tap()
        XCTAssertTrue(app.buttons["reminders.save"].waitForExistence(timeout: 5), "Date picker closes on confirmation")
        XCTAssertFalse(app.buttons["reminders.when"].label.contains("ta sana"), "One date has a date summary")
        let originalTime = app.buttons["reminders.time"].label
        app.buttons["reminders.time"].tap()
        XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.pickerWheels.count, 2, "24-hour time has only hours and minutes")
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "23")
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "45")
        capture(app, "Eslatmalar-24-hour")
        app.buttons["reminders.picker.close"].tap()
        XCTAssertEqual(app.buttons["reminders.time"].label, originalTime, "Close discards time changes")
        app.buttons["reminders.time"].tap()
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "23")
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "45")
        app.buttons["reminders.picker.select"].tap()
        XCTAssertTrue(app.buttons["reminders.time"].label.contains("23:45"))
        app.buttons["reminders.when"].tap(); app.buttons["reminders.when.date"].tap()
        app.swipeUp()
        let other = app.buttons["reminders.day." + otherKey]
        if !other.exists { app.buttons["reminders.calendar.next"].tap() }
        XCTAssertTrue(other.waitForExistence(timeout: 5)); other.tap()
        capture(app, "Eslatmalar-multiple-dates")
        app.buttons["reminders.picker.select"].tap()
        XCTAssertTrue(app.buttons["reminders.when"].label.contains("2 ta sana"))
        let monthName = DateFormatter(); monthName.locale = Locale(identifier: "uz_Latn_UZ")
        monthName.calendar = calendar; monthName.timeZone = calendar.timeZone
        let currentYear = calendar.component(.year, from: Date())
        monthName.dateFormat = [nextDay, otherDay].contains { calendar.component(.year, from: $0) != currentYear } ? "MMMM yyyy" : "MMMM"
        let firstDay = calendar.component(.day, from: nextDay), secondDay = calendar.component(.day, from: otherDay)
        let expectedDates = calendar.isDate(nextDay, equalTo: otherDay, toGranularity: .month) ?
            "\(firstDay), \(secondDay)-" + monthName.string(from: otherDay) :
            "\(firstDay)-" + monthName.string(from: nextDay) + ", \(secondDay)-" + monthName.string(from: otherDay)
        XCTAssertTrue(app.buttons["reminders.when"].label.contains(expectedDates), "Date details appear under the count")
        XCTAssertTrue(app.staticTexts["Qachon"].isHittable, "The field name stays visible beside the summary")
        XCTAssertLessThan(app.buttons["reminders.when"].frame.height, 90, "Two-line summary stays compact")
        app.buttons["reminders.when"].tap(); app.buttons["reminders.when.date"].tap()
        app.buttons["reminders.day." + otherKey].tap()
        app.buttons["reminders.when.back"].tap()
        app.buttons["reminders.when.weekdays"].tap()
        app.buttons["reminders.when.back"].tap()
        app.buttons["reminders.when.date"].tap()
        XCTAssertTrue(app.buttons["reminders.day." + nextKey].isSelected)
        XCTAssertTrue(app.buttons["reminders.day." + otherKey].isSelected,
                      "Back preserves all previously selected dates")
        app.buttons["reminders.when.back"].tap()
        app.buttons["reminders.picker.close"].tap()
        XCTAssertTrue(app.buttons["reminders.when"].label.contains("2 ta sana"), "Close discards repetition changes")
        capture(app, "Qachon-multiple-summary")
        app.buttons["reminders.when"].tap()
        XCTAssertFalse(app.buttons["reminders.when.today"].exists)
        XCTAssertFalse(app.switches["reminders.when.daily"].exists)
        app.buttons["reminders.when.date"].tap()
        let daily = app.switches["reminders.when.daily"]
        daily.tap()
        let today = app.staticTexts["reminders.day." + f.string(from: Date())]
        XCTAssertTrue(today.isSelected)
        capture(app, "Sana-har-kuni")
        app.buttons["reminders.calendar.next"].tap()
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: Date())!
        let nextMonthDay = app.staticTexts["reminders.day." + f.string(from: nextMonth)]
        XCTAssertTrue(nextMonthDay.isSelected)
        daily.tap()
        XCTAssertTrue(day.isSelected)
        if !other.exists { app.buttons["reminders.calendar.next"].tap() }
        XCTAssertTrue(other.isSelected)
        daily.tap()
        app.buttons["reminders.picker.select"].tap()
        XCTAssertTrue(app.buttons["reminders.when"].label.contains("Har kuni"))
        app.buttons["reminders.when"].tap(); app.buttons["reminders.when.date"].tap()
        daily.tap()
        app.buttons["reminders.picker.select"].tap()
        XCTAssertTrue(app.buttons["reminders.when"].label.contains(expectedDates))
        app.buttons["reminders.editor.close"].tap()
        XCTAssertTrue(app.buttons["reminders.add"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "reminders.row.", "Saqlanmaydigan sinov")).firstMatch.exists)
    }
    func testWhenWeekdaySummary() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["Eslatmalar"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Eslatmalar"].tap(); app.buttons["reminders.add"].tap()
        let when = app.buttons["reminders.when"]
        XCTAssertTrue(when.waitForExistence(timeout: 5))
        XCTAssertTrue(when.staticTexts["Qachon"].isHittable)
        XCTAssertLessThan(when.frame.height, app.buttons["reminders.time"].frame.height + 30)
        capture(app, "Yangi-eslatma-jadval")
        app.buttons["reminders.when"].tap(); app.buttons["reminders.when.weekdays"].tap()
        app.swipeUp()
        func setWeekday(_ name: String, selected: Bool) {
            let toggle = app.switches[name]
            let expected = selected ? "1" : "0"
            guard toggle.value as? String != expected else { return }
            let control = toggle.switches.firstMatch
            (control.exists ? control : toggle).tap()
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected), object: toggle)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed, name)
        }
        for name in ["Du", "Se", "Ch", "Pa", "Ju", "Sh", "Ya"] {
            setWeekday(name, selected: true)
        }
        XCTAssertTrue(app.buttons["reminders.picker.select"].isEnabled)
        app.buttons["reminders.picker.select"].tap()
        XCTAssertTrue(app.buttons["reminders.when"].label.contains("Har kuni"))
        XCTAssertTrue(app.buttons["reminders.when"].label.contains("Du, Se, Ch, Pa, Ju, Sh, Ya kunlari"))
        XCTAssertTrue(app.staticTexts["Qachon"].isHittable)
        XCTAssertLessThan(app.buttons["reminders.when"].frame.height, 90, "Long details truncate instead of enlarging the row")
        capture(app, "Qachon-long-weekdays-summary")
        app.buttons["reminders.when"].tap(); app.buttons["reminders.when.weekdays"].tap()
        app.swipeUp()
        for name in ["Ch", "Pa", "Sh", "Ya"] {
            setWeekday(name, selected: false)
        }
        app.buttons["reminders.picker.select"].tap()
        XCTAssertTrue(app.buttons["reminders.when"].label.contains("Haftada 3 kun"))
        XCTAssertTrue(app.buttons["reminders.when"].label.contains("Du, Se, Ju kunlari"))
        capture(app, "Qachon-weekdays-summary")
        app.buttons["reminders.editor.close"].tap()
    }
    func testPrayerAndCustomWeekdayScreens() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launch()
        let testTitle = "Qur’on o‘qish " + String(UUID().uuidString.prefix(4))
        XCTAssertTrue(app.tabBars.buttons["Eslatmalar"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Eslatmalar"].tap()
        app.buttons["reminders.add"].tap()
        let title = app.textFields["reminders.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText(testTitle)
        app.swipeUp()
        app.buttons["reminders.time"].tap()
        app.segmentedControls["reminders.timeKind"].buttons["Namozga bog‘lash"].tap()
        capture(app, "Eslatmalar-prayer")
        app.buttons["reminders.picker.select"].tap()
        let repeatRow = app.buttons["reminders.when"]
        if !repeatRow.exists { app.swipeUp() }
        XCTAssertTrue(repeatRow.waitForExistence(timeout: 5)); repeatRow.tap()
        app.buttons["reminders.when.weekdays"].tap()
        XCTAssertTrue(app.switches["Du"].waitForExistence(timeout: 5))
        capture(app, "Eslatmalar-weekdays")
        app.buttons["reminders.picker.select"].tap()
        app.buttons["reminders.save"].tap()
        XCTAssertTrue(app.buttons["reminders.add"].waitForExistence(timeout: 5))
        app.buttons["reminders.browse"].tap()
        let item = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND (identifier BEGINSWITH %@ OR identifier BEGINSWITH %@)", testTitle, "reminders.row.", "reminders.unresolved.")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10)); item.tap()
        if app.buttons["reminders.edit"].waitForExistence(timeout: 2) { app.buttons["reminders.edit"].tap() }
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        app.swipeUp()
        let delete = app.buttons["reminders.editor.delete"]
        if !delete.isHittable { app.swipeUp() }
        XCTAssertTrue(delete.waitForExistence(timeout: 5)); delete.tap()
        app.sheets.buttons["O‘chirish"].tap()
        XCTAssertTrue(app.buttons["reminders.add"].waitForExistence(timeout: 5))
        XCTAssertFalse(item.exists)
    }
    func testReminderJourney() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let testTitle = "Calendar check " + String(UUID().uuidString.prefix(4))
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Eslatmalar"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Eslatmalar"].tap()
        capture(app, "Eslatmalar-today")
        app.buttons["reminders.add"].tap()
        let title = app.textFields["reminders.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText(testTitle)
        app.swipeUp()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tashkent")!
        let f = DateFormatter(); f.calendar = calendar; f.timeZone = calendar.timeZone; f.dateFormat = "yyyy-MM-dd"
        let today = Date()
        XCTAssertTrue(app.buttons["reminders.when"].label.contains("Bugun"))
        app.buttons["reminders.when"].tap()
        app.buttons["reminders.when.date"].tap()
        app.switches["reminders.when.daily"].tap()
        app.buttons["reminders.picker.select"].tap()
        app.buttons["reminders.save"].tap()
        XCTAssertTrue(app.buttons["reminders.add"].waitForExistence(timeout: 8))
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "reminders.row.", testTitle)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "reminders.complete.")).count, 0)
        app.buttons["reminders.browse"].tap()
        let dateButton = app.buttons["reminders.browse.date"]
        XCTAssertTrue(dateButton.waitForExistence(timeout: 5))
        let initialLabel = dateButton.label
        app.buttons["reminders.browse.next"].tap()
        XCTAssertNotEqual(dateButton.label, initialLabel)
        XCTAssertTrue(row.exists, "Future daily recurrence remains visible while today is still pending")
        app.buttons["reminders.browse.previous"].tap()
        XCTAssertEqual(dateButton.label, initialLabel)
        app.buttons["reminders.browse.previous"].tap()
        XCTAssertFalse(row.exists, "No occurrence before its start date")
        app.buttons["reminders.browse.next"].tap()
        let nextDay = calendar.date(byAdding: .day, value: 2, to: today)!
        let nextKey = f.string(from: nextDay)
        dateButton.tap()
        let nextCell = app.buttons["reminders.day." + nextKey]
        if !nextCell.exists { app.buttons["reminders.calendar.next"].tap() }
        nextCell.tap()
        app.buttons["reminders.browse.cancel"].tap()
        XCTAssertEqual(dateButton.label, initialLabel, "Cancel leaves the selected day unchanged")
        dateButton.tap()
        if !nextCell.exists { app.buttons["reminders.calendar.next"].tap() }
        nextCell.tap()
        capture(app, "Eslatmalar-date-picker")
        app.buttons["reminders.browse.select"].tap()
        XCTAssertNotEqual(dateButton.label, initialLabel)
        XCTAssertTrue(row.exists, "Selected-date list includes repeating reminders")
        capture(app, "Eslatmalar-date-browser")
        row.tap()
        XCTAssertTrue(app.buttons["reminders.edit"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["reminders.detail.complete"].exists)
        XCTAssertFalse(app.buttons["reminders.snooze.10"].exists)
        app.buttons["reminders.edit"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText(" updated")
        app.buttons["reminders.save"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("updated"))
        app.terminate(); app.launch()
        app.tabBars.buttons["Eslatmalar"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Reminder survives relaunch")
        row.tap(); app.buttons["reminders.delete"].tap()
        app.sheets.buttons["O‘chirish"].tap()
        XCTAssertTrue(app.buttons["reminders.add"].waitForExistence(timeout: 5))
        XCTAssertFalse(row.exists)
        app.buttons["Eslatmalar sozlamalari"].tap()
        let notificationToggle = app.switches["reminders.notifications"]
        let soundToggle = app.switches["reminders.sound"]
        XCTAssertTrue(notificationToggle.waitForExistence(timeout: 5))
        let oldNotifications = notificationToggle.value as? String
        let oldSound = soundToggle.value as? String
        notificationToggle.tap()
        app.buttons["reminders.settings.close"].tap()
        app.buttons["Eslatmalar sozlamalari"].tap()
        XCTAssertTrue(notificationToggle.waitForExistence(timeout: 5))
        XCTAssertEqual(notificationToggle.value as? String, oldNotifications)
        XCTAssertEqual(soundToggle.value as? String, oldSound)
        app.buttons["reminders.settings.close"].tap()
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }
}
