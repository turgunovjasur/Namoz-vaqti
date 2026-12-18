import XCTest

final class ReminderUITests: XCTestCase {
    private func dayButton(_ date: Date, in app: XCUIApplication) -> XCUIElement {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "uz_Latn_UZ")
        formatter.timeZone = TimeZone(identifier: "Asia/Tashkent")
        formatter.dateFormat = "d-MMMM"
        return app.collectionViews.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", ", " + formatter.string(from: date))
        ).firstMatch
    }

    private func addDay(_ date: Date, in app: XCUIApplication) {
        app.buttons["reminders.when.addDay"].tap()
        let day = dayButton(date, in: app)
        if !day.exists { app.buttons["DatePicker.NextMonth"].tap() }
        day.tap()
        XCTAssertTrue(app.buttons["DatePicker.NextMonth"].waitForNonExistence(timeout: 3))
    }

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
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                                                   "reminders.row.", name)).firstMatch
        XCTAssertTrue(app.buttons["reminders.add"].waitForExistence(timeout: 8))
        XCTAssertFalse(row.exists)
        selectDay(Calendar.current.date(byAdding: .day, value: 1, to: Date())!, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("00:00"))
        row.tap()
        app.buttons["reminders.delete"].tap()
        app.sheets.buttons["O‘chirish"].tap()
        XCTAssertFalse(row.exists)
    }

    private func inlineDay(_ date: Date, in app: XCUIApplication) -> XCUIElement {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Tashkent")
        formatter.dateFormat = "yyyy-MM-dd"
        return app.buttons["reminders.day." + formatter.string(from: date)]
    }

    private func selectDay(_ date: Date, in app: XCUIApplication) {
        let day = inlineDay(date, in: app)
        if !day.exists {
            app.buttons[date < Date() ? "reminders.previousMonth" : "reminders.nextMonth"].tap()
        }
        day.tap()
    }

    func testChecklistReminderProductsAndSearch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let name = "Bozor " + String(UUID().uuidString.prefix(6))
        app.launch()
        app.tabBars.buttons["Eslatmalar"].tap()
        app.segmentedControls.buttons["Ro‘yxatlar"].tap()
        app.buttons["reminders.createList"].tap()
        app.textFields["reminders.title"].typeText(name)
        let product = "Sut " + String(UUID().uuidString.prefix(4))
        let productFields = app.textFields.matching(identifier: "Mahsulot nomi")
        productFields.firstMatch.tap()
        productFields.firstMatch.typeText(product)
        app.buttons["Mahsulot qo‘shish"].tap()
        productFields.element(boundBy: 1).typeText("Non")
        app.buttons["reminders.dismissKeyboard"].tap()
        app.switches["reminders.list.alarm"].switches.firstMatch.tap()
        app.buttons["reminders.when"].tap()
        XCTAssertTrue(app.buttons["reminders.when.date"].exists)
        XCTAssertTrue(app.buttons["reminders.when.weekdays"].exists)
        app.buttons["reminders.picker.close"].tap()
        app.buttons["reminders.time"].tap()
        XCTAssertTrue(app.pickerWheels.firstMatch.exists)
        app.buttons["reminders.picker.select"].tap()
        app.buttons["reminders.save"].tap()

        let edit = app.buttons["Ro‘yxatni tahrirlash"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Non"].exists)
        let check = app.buttons[product]
        check.tap()
        XCTAssertEqual(check.value as? String, "Olindi")
        edit.tap()
        let titleField = app.textFields["reminders.title"]
        titleField.tap()
        titleField.typeText(" yangi")
        let first = productFields.firstMatch
        first.tap()
        first.typeText(" katta")
        app.buttons["reminders.save"].tap()
        let changedProduct = product + " katta"
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons[changedProduct].value as? String, "Olindi")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Qidiruv"].tap()
        let field = app.searchFields.firstMatch
        field.tap(); field.typeText(changedProduct)
        let result = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name + " yangi")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons[changedProduct].value as? String, "Olindi")
        edit.tap()
        app.buttons["reminders.editor.delete"].tap()
        app.sheets.buttons["O‘chirish"].tap()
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
        addDay(tomorrow, in: app)
        app.buttons["reminders.picker.select"].tap()
        app.buttons["reminders.save"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture(app, "Reminder-card-dates-today")
        XCTAssertTrue(row.label.contains("2 ta sana"), "Card uses the same short schedule heading as Qachon")
        let f = DateFormatter(); f.locale = Locale(identifier: "uz_Latn_UZ"); f.timeZone = calendar.timeZone; f.dateFormat = "MMMM"
        XCTAssertTrue(row.label.contains(f.string(from: tomorrow)), "Selected dates appear below the count")
        selectDay(tomorrow, in: app)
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
        let heading = app.staticTexts["reminders.dayHeading"]
        let original = heading.label
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tashkent")!
        let next = calendar.date(byAdding: .month, value: 1, to: Date())!
        app.buttons["reminders.nextMonth"].tap()
        let nextButton = inlineDay(next, in: app)
        let nextLabel = nextButton.label
        nextButton.tap()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "uz_Latn_UZ")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "d-MMMM"
        XCTAssertTrue(heading.label.contains(formatter.string(from: next)), "Tapped \(nextLabel), got \(heading.label)")
        app.buttons["reminders.previousMonth"].tap()
        let todayButton = inlineDay(Date(), in: app)
        let todayLabel = todayButton.label
        todayButton.tap()
        XCTAssertEqual(heading.label, original, "Tapped " + todayLabel)
        capture(app, "Eslatmalar-kalendar")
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
        app.buttons["reminders.removeDay." + f.string(from: Date())].tap()
        XCTAssertTrue(app.buttons["reminders.picker.select"].exists,
                      "The schedule can be edited until confirmed")
        XCTAssertFalse(app.buttons["reminders.picker.select"].isEnabled, "An empty date selection cannot be confirmed")
        addDay(nextDay, in: app)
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
        addDay(otherDay, in: app)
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
        app.buttons["reminders.removeDay." + otherKey].tap()
        app.buttons["reminders.when.back"].tap()
        app.buttons["reminders.when.weekdays"].tap()
        app.buttons["reminders.when.back"].tap()
        app.buttons["reminders.when.date"].tap()
        XCTAssertTrue(app.buttons["reminders.removeDay." + nextKey].exists)
        XCTAssertTrue(app.buttons["reminders.removeDay." + otherKey].exists,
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
        XCTAssertTrue(app.buttons["DatePicker.NextMonth"].exists)
        capture(app, "Sana-har-kuni")
        app.buttons["DatePicker.NextMonth"].tap()
        XCTAssertTrue(app.switches["reminders.when.daily"].exists)
        daily.tap()
        XCTAssertTrue(app.buttons["reminders.removeDay." + nextKey].exists)
        XCTAssertTrue(app.buttons["reminders.removeDay." + otherKey].exists)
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
        let heading = app.staticTexts["reminders.dayHeading"]
        let initialLabel = heading.label
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        selectDay(tomorrow, in: app)
        XCTAssertNotEqual(heading.label, initialLabel)
        XCTAssertTrue(row.exists, "Selected date includes repeating reminders")
        capture(app, "Eslatmalar-selected-day")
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
