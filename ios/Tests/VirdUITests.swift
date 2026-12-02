import XCTest

final class VirdUITests: XCTestCase {
    private func launch(backlog: Bool = false, readingLayout: String? = nil, largeText: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["VIRD_UI_TEST_SESSION"] = UUID().uuidString
        if backlog { app.launchEnvironment["VIRD_UI_TEST_BACKLOG"] = "1" }
        app.launchArguments = ["-app.appearance", "dark"]
        if largeText {
            app.launchArguments = ["-app.appearance", "light", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        let permission = systemAllowButton
        if permission.exists { permission.tap() }
        app.launch()
        if let readingLayout {
            app.tabBars.buttons["Qori"].tap()
            app.buttons["Qori sozlamalari"].tap()
            app.buttons[readingLayout].tap()
            app.buttons["Yopish"].tap()
            app.buttons["qori.vird"].tap()
        } else {
            enterVird(in: app)
        }
        return app
    }

    private var systemAllowButton: XCUIElement {
        XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts
            .containing(NSPredicate(format: "label CONTAINS[c] %@", "Yordamchi")).buttons.matching(
            NSPredicate(format: "label IN %@", ["Allow", "Разрешить"])
        ).firstMatch
    }

    private func enterVird(in app: XCUIApplication) {
        app.tabBars.buttons["Qori"].tap()
        let link = app.buttons["qori.vird"]
        XCTAssertTrue(link.waitForExistence(timeout: 12))
        link.tap()
    }

    private func disableNotifications(in app: XCUIApplication) {
        let row = app.switches["vird.notifications"]
        let control = row.switches.firstMatch.exists ? row.switches.firstMatch : row
        XCTAssertTrue(control.waitForExistence(timeout: 4))
        if control.value as? String == "1" { control.tap() }
        XCTAssertEqual(control.value as? String, "0")
    }

    private func tapMushaf(_ page: Int, in app: XCUIApplication) {
        let mushaf = app.descendants(matching: .any)["vird.mushaf.\(page)"].firstMatch
        XCTAssertTrue(mushaf.waitForExistence(timeout: 5))
        mushaf.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5)).tap()
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testBookmarkFromVirdReopensTheSameVerseInQori() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["VIRD_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.appearance", "dark", "-qori.readingLayout", "Mushaf",
                               "-qori.mushafVerseStart", "newLine", "-qori.arabicSize", "30",
                               "-qori.mushafAlignment", "right"]
        app.launch()
        enterVird(in: app)
        disableNotifications(in: app)
        app.buttons["vird.save"].tap()
        app.buttons["vird.today"].tap()
        tapMushaf(1, in: app)
        let settings = app.buttons["qori.reader.settings"]
        XCTAssertTrue(settings.isHittable)
        capture("01-vird-panel", in: app)
        settings.tap()
        XCTAssertTrue(app.navigationBars["O‘qish sozlamalari"].exists)
        capture("02-oqish-sozlamalari", in: app)
        app.buttons["Yopish"].tap()
        XCTAssertTrue(settings.waitForNonExistence(timeout: 6))
        let vird = app.descendants(matching: .any)["vird.mushaf.1"].firstMatch
        func holdLine(in reader: XCUIElement, y: CGFloat) {
            reader.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0))
                .withOffset(CGVector(dx: 0, dy: y)).press(forDuration: 0.8)
        }
        holdLine(in: vird, y: 95)
        XCTAssertTrue(app.staticTexts["Fotiha · 2-oyat"].waitForExistence(timeout: 4))
        capture("03-oyatni-saqlash", in: app)
        app.buttons["qori.bookmark.save"].tap()
        tapMushaf(1, in: app)
        app.buttons["qori.reader.back"].tap()
        XCTAssertTrue(app.buttons["vird.today"].waitForExistence(timeout: 4))
        app.terminate()
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        capture("04-qori", in: app)
        app.buttons["qori.saved"].tap()
        let item = app.buttons["qori.saved.1:2"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        capture("05-saqlangan-oyatlar", in: app)
        item.tap()
        let reader = app.descendants(matching: .any)["qori.mushaf.1"].firstMatch
        XCTAssertTrue(reader.waitForExistence(timeout: 5))
        XCTAssertTrue(settings.waitForNonExistence(timeout: 6))
        holdLine(in: reader, y: 35)
        XCTAssertTrue(app.staticTexts["Fotiha · 2-oyat"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["qori.bookmark.save"].isEnabled)
        app.buttons["Yopish"].tap()
        reader.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        capture("06-qori-panel", in: app)
        settings.tap()
        XCTAssertTrue(app.navigationBars["O‘qish sozlamalari"].exists)
    }

    func testDirectPaceEntryWithLargeText() {
        let app = launch(largeText: true)
        let field = app.textFields["vird.pagesPerDay"]
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        field.doubleTap()
        field.typeText("0")
        XCTAssertEqual(field.value as? String, "0")
        let save = app.buttons["vird.save"]
        XCTAssertFalse(save.isEnabled)
        field.doubleTap()
        field.typeText("20")
        XCTAssertEqual(field.value as? String, "20")
        let done = app.buttons["Klaviaturani yopish"]
        if done.exists { done.tap() }
        let preview = app.staticTexts["vird.preview"]
        if !preview.isHittable { app.swipeDown() }
        XCTAssertTrue(preview.label.contains("31"))
        XCTAssertTrue(save.isEnabled)
        capture("07-yirik-matn", in: app)
    }

    func testXatmShowsDurationAndUsesMushafUntilExplicitCompletion() {
        let app = launch(readingLayout: "Mushaf")
        let preview = app.staticTexts["vird.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(preview.label.contains("302"))
        XCTAssertFalse(app.buttons["Kunlik o‘qish"].exists)
        capture("01-xatm-sozlamalari", in: app)
        app.buttons["vird.increment"].tap()
        XCTAssertTrue(preview.label.contains("202"))
        app.buttons["vird.decrement"].tap()
        disableNotifications(in: app)
        XCTAssertFalse(app.buttons["vird.start"].exists)
        app.buttons["vird.save"].tap()
        let read = app.buttons["vird.today"]
        XCTAssertTrue(read.waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Fotiha 1-oyatidan Baqara 5-oyatigacha"].exists)
        capture("02-bugungi-vird", in: app)
        read.tap()
        let complete = app.buttons["vird.complete"]
        let back = app.buttons["qori.reader.back"]
        XCTAssertTrue(app.descendants(matching: .any)["vird.mushaf.1"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(complete.exists)
        XCTAssertFalse(back.exists)
        capture("03-mushaf-toliq", in: app)
        tapMushaf(1, in: app)
        XCTAssertTrue(complete.isHittable)
        XCTAssertTrue(back.isHittable)
        capture("03-mushaf-tugmalar", in: app)
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: complete)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 5), .completed)
        XCTAssertFalse(back.exists)
        app.terminate()
        app.launch()
        enterVird(in: app)
        XCTAssertTrue(read.waitForExistence(timeout: 6), "Opening the assigned pages must preserve their unread state.")
        read.tap()
        tapMushaf(1, in: app)
        complete.tap()
        XCTAssertTrue(app.descendants(matching: .any)["vird.mushaf.2"].firstMatch.waitForExistence(timeout: 6))
        tapMushaf(2, in: app)
        back.tap()
        XCTAssertTrue(app.staticTexts["Bugun 1/2 sahifa o‘qildi"].waitForExistence(timeout: 6))
        capture("14-bitta-sahifa-oqildi", in: app)
        app.terminate()
        app.launch()
        enterVird(in: app)
        XCTAssertTrue(app.staticTexts["Bugun 1/2 sahifa o‘qildi"].waitForExistence(timeout: 6))
        XCTAssertEqual(read.label, "Davom etish")
        read.tap()
        tapMushaf(2, in: app)
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["vird.mushaf.2"].firstMatch.exists)
        complete.tap()
        let done = app.descendants(matching: .any)["vird.today.complete"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Baqara 6–24-oyatlar"].exists)
        capture("04-oqildi", in: app)
        app.buttons["vird.extra"].tap()
        tapMushaf(3, in: app)
        complete.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Baqara 17–29-oyatlar"].exists)
        capture("15-qoshimcha-sahifa", in: app)
        app.terminate()
        app.launch()
        enterVird(in: app)
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        XCTAssertFalse(read.exists)
        app.buttons["vird.settings"].tap()
        app.buttons["vird.increment"].tap()
        app.buttons["vird.save"].tap()
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        XCTAssertFalse(read.exists)
        app.buttons["vird.settings"].tap()
        app.buttons["vird.decrement"].tap()
        app.buttons["vird.save"].tap()
        XCTAssertTrue(app.staticTexts["Baqara 17–29-oyatlar"].waitForExistence(timeout: 6))
    }

    func testReplacingXatmRequiresExplicitConfirmation() {
        let app = launch()
        let save = app.buttons["vird.save"]
        disableNotifications(in: app)
        app.buttons["vird.decrement"].tap()
        save.tap()
        app.buttons["vird.today"].tap()
        if !app.buttons["vird.complete"].exists { tapMushaf(1, in: app) }
        app.buttons["vird.complete"].tap()
        let finished = app.staticTexts["vird.today.complete"]
        XCTAssertTrue(finished.waitForExistence(timeout: 6))
        let newPlan = app.buttons["vird.newPlan"]
        XCTAssertFalse(newPlan.exists)

        func openWarning() {
            app.buttons["vird.settings"].tap()
            newPlan.tap()
            XCTAssertTrue(app.navigationBars["Yangi xatm"].waitForExistence(timeout: 5))
            disableNotifications(in: app)
            save.tap()
        }
        openWarning()
        let alert = app.alerts["Hozirgi xatm o‘chirilsinmi?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
            "1 sahifa o‘qigansiz", "tiklab bo‘lmaydi")).firstMatch.exists)
        capture("xatmni-almashtirish-ogohlantirishi", in: app)
        alert.buttons["Bekor qilish"].tap()
        app.terminate()
        app.launch()
        enterVird(in: app)
        XCTAssertTrue(finished.waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["1-sahifa"].exists)

        openWarning()
        alert.buttons["Natijani o‘chirib, yangidan boshlash"].tap()
        XCTAssertTrue(app.buttons["vird.today"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["1–2-sahifalar"].exists)
        XCTAssertFalse(finished.exists)
    }

    func testNotificationSoundAndScheduleCanBeChangedIndependently() {
        let app = launch()
        func toggle(_ id: String) -> XCUIElement {
            let row = app.switches[id]
            return row.switches.firstMatch.exists ? row.switches.firstMatch : row
        }
        app.buttons["vird.interval"].tap()
        app.buttons["Har 6 soatda"].tap()
        app.buttons["vird.save"].tap()
        let settings = app.buttons["vird.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let schedule = app.staticTexts["vird.schedule.preview"]
        XCTAssertTrue(schedule.waitForExistence(timeout: 5))
        XCTAssertTrue(schedule.label.contains("08:00, 14:00 va 20:00"))
        XCTAssertEqual(toggle("vird.sound").value as? String, "1")
        capture("11-xatm-sozlamalari", in: app)

        toggle("vird.sound").tap()
        XCTAssertEqual(toggle("vird.notifications").value as? String, "1")
        XCTAssertTrue(schedule.exists)
        app.buttons["vird.save"].tap()
        settings.tap()
        XCTAssertEqual(toggle("vird.sound").value as? String, "0")
        capture("12-ovozsiz", in: app)

        toggle("vird.notifications").tap()
        XCTAssertFalse(app.switches["vird.sound"].exists)
        XCTAssertFalse(app.buttons["vird.start"].exists)
        XCTAssertTrue(app.buttons["vird.save"].isEnabled)
        capture("13-bildirishnoma-ochirilgan", in: app)
        toggle("vird.notifications").tap()
        XCTAssertEqual(toggle("vird.sound").value as? String, "0")
        XCTAssertTrue(schedule.label.contains("08:00, 14:00 va 20:00"))
    }

    func testXatmSetupAndPrayerTimePicker() {
        let app = launch()
        app.buttons["vird.start"].tap()
        XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
        app.buttons["vird.start"].tap()
        app.buttons["Namozga bog‘lash"].tap()
        XCTAssertTrue(app.buttons["vird.prayer"].waitForExistence(timeout: 4))
        capture("05-namozga-boglash", in: app)
        app.buttons["vird.save"].tap()
        XCTAssertTrue(app.buttons["vird.today"].waitForExistence(timeout: 6))
        app.buttons["vird.settings"].tap()
        XCTAssertTrue(app.buttons["vird.prayer"].waitForExistence(timeout: 4))
    }

    func testScheduledNotificationOpensTheUnreadPage() throws {
        let app = launch(readingLayout: "Oyatma-oyat")
        app.buttons["vird.decrement"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let permission = app.buttons["Bildirishnomalarga ruxsat berish"]
        if permission.exists {
            permission.tap()
            let allow = systemAllowButton
            XCTAssertTrue(allow.waitForExistence(timeout: 6))
            allow.tap()
        }
        app.buttons["vird.start"].tap()
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.firstMatch.waitForExistence(timeout: 5))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tashkent"))
        let next = Date().addingTimeInterval(95)
        let parts = calendar.dateComponents([.hour, .minute], from: next)
        wheels.element(boundBy: 0).adjust(toPickerWheelValue: String(format: "%02d", try XCTUnwrap(parts.hour)))
        wheels.element(boundBy: 1).adjust(toPickerWheelValue: String(format: "%02d", try XCTUnwrap(parts.minute)))
        app.buttons["vird.save"].tap()
        XCTAssertTrue(app.buttons["vird.today"].waitForExistence(timeout: 8))
        XCUIDevice.shared.press(.home)
        let notification = springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Bugun 1-sahifani o‘qing.")
        ).firstMatch
        XCTAssertTrue(notification.waitForExistence(timeout: 110))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "09-vird-bildirishnomasi"
        attachment.lifetime = .keepAlways
        add(attachment)
        notification.tap()
        XCTAssertTrue(app.buttons["vird.complete"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["qori.byVerse.list"].firstMatch.exists)
        capture("06-oyatma-oyat", in: app)
    }

    func testXatmBacklogIsDistinctFromToday() {
        let app = launch(backlog: true)
        let read = app.buttons["vird.today"]
        XCTAssertTrue(read.waitForExistence(timeout: 6))
        XCTAssertEqual(read.label, "O‘qishni boshlash")
        XCTAssertTrue(app.navigationBars["Xatm rejasi"].exists)
        XCTAssertTrue(app.staticTexts["Bugungi vird"].exists)
        XCTAssertTrue(app.staticTexts["Avvalgi kunlardan"].exists)
        XCTAssertTrue(app.staticTexts["3 sahifa qolgan"].exists)
        let overdue = app.buttons["vird.overdue.1"]
        XCTAssertTrue(overdue.waitForExistence(timeout: 4))
        capture("08-xatm-bugun-va-qolgan", in: app)
        overdue.tap()
        if !app.buttons["vird.complete"].exists { tapMushaf(1, in: app) }
        app.buttons["vird.complete"].tap()
        XCTAssertFalse(overdue.exists)
        XCTAssertTrue(app.buttons["vird.today"].exists)
    }

    func testDailyGoalAfterFiveMissedDays() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["VIRD_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["VIRD_UI_TEST_BACKLOG"] = "daily"
        app.launchArguments = ["-qori.readingLayout", "Oyatma-oyat"]
        app.launch()
        enterVird(in: app)
        XCTAssertTrue(app.staticTexts["To‘xtagan joyingiz"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["9–10-sahifalar"].exists)
        XCTAssertTrue(app.staticTexts["Reja: kuniga 2 sahifa"].exists)
        let bar = app.navigationBars.firstMatch
        let title = bar.staticTexts["Xatm rejasi"]
        XCTAssertTrue(title.exists)
        XCTAssertLessThanOrEqual(bar.buttons["BackButton"].frame.maxX, title.frame.minX + 1)
        XCTAssertLessThan(title.frame.midX, app.frame.midX)
        XCTAssertFalse(bar.buttons["app.settings"].exists)
        let shortfall = app.descendants(matching: .any)["vird.shortfall"].firstMatch
        XCTAssertTrue(shortfall.label.contains("5 kun") && shortfall.label.contains("10 sahifa"))
        let progress = app.descendants(matching: .any)["vird.progress"].firstMatch
        let monthTitle = app.staticTexts["Oylik faollik"]
        XCTAssertTrue(progress.label.contains("8 / 604"))
        XCTAssertLessThan(shortfall.frame.maxY, progress.frame.minY)
        XCTAssertLessThan(progress.frame.maxY, monthTitle.frame.minY)
        let start = app.buttons["vird.today"]
        let buttonY = start.frame.minY
        capture("xatm-kartalar-tartibi", in: app)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tashkent")!
        let now = Date()
        let today = calendar.component(.day, from: now)
        let activeDays = (6...9).filter { today > $0 }.count
        let summary = app.staticTexts["vird.month.summary"]
        app.scrollViews.firstMatch.swipeUp()
        XCTAssertTrue(summary.isHittable)
        XCTAssertLessThanOrEqual(summary.frame.maxY, start.frame.minY)
        XCTAssertEqual(start.frame.minY, buttonY, accuracy: 1)
        XCTAssertEqual(summary.label, "\(activeDays) kun o‘qildi · \(activeDays * 2) sahifa")
        let todayCell = app.buttons["vird.month.day.\(today)"]
        XCTAssertTrue(todayCell.label.contains("Bugun") && todayCell.label.contains("0 sahifa"))
        let detail = app.descendants(matching: .any)["vird.month.detail"].firstMatch
        XCTAssertFalse(detail.exists)
        todayCell.tap()
        XCTAssertTrue(detail.label.contains("Sahifa o‘qilmagan"))
        todayCell.tap()
        XCTAssertFalse(detail.exists)
        if today > 6 {
            if today > 9 {
                app.buttons["vird.month.day.\(today - 9)"].tap()
                XCTAssertTrue(detail.label.contains("Fotiha, 1–7-oyatlar · Baqara, 1–5-oyatlar"))
            }
            let lastRead = app.buttons["vird.month.day.\(today - 6)"]
            lastRead.tap()
            XCTAssertTrue(detail.label.contains("Baqara surasi, 38–57-oyatlar"))
            XCTAssertTrue(detail.label.contains("7–8-sahifalar"))
            capture("xatm-kun-oyatlari", in: app)
            todayCell.tap()
            XCTAssertTrue(detail.label.contains("Sahifa o‘qilmagan"))
            app.staticTexts["Oylik faollik"].tap()
            XCTAssertFalse(detail.exists)
        }
        let previous = app.buttons["Oldingi oy"]
        let next = app.buttons["Keyingi oy"]
        let month = app.staticTexts["vird.month.title"]
        let currentTitle = month.label
        XCTAssertFalse(next.isEnabled)
        todayCell.tap()
        XCTAssertTrue(detail.exists)
        previous.tap()
        XCTAssertFalse(detail.exists)
        let previousTitle = month.label
        XCTAssertNotEqual(previousTitle, currentTitle)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'vird.month.day.' AND label CONTAINS 'Bugun'")).firstMatch.exists)
        let previousActiveDays = 4 - activeDays
        XCTAssertEqual(summary.label, "\(previousActiveDays) kun o‘qildi · \(previousActiveDays * 2) sahifa")
        if previousActiveDays > 0 {
            let firstRead = calendar.date(byAdding: .day, value: -9, to: now)!
            app.buttons["vird.month.day.\(calendar.component(.day, from: firstRead))"].tap()
            XCTAssertTrue(detail.label.contains("1–2-sahifalar"))
        }
        previous.tap()
        XCTAssertNotEqual(month.label, previousTitle)
        XCTAssertEqual(summary.label, "0 kun o‘qildi · 0 sahifa")
        next.tap()
        XCTAssertEqual(month.label, previousTitle)
        next.tap()
        XCTAssertEqual(month.label, currentTitle)
        XCTAssertFalse(next.isEnabled)
        XCTAssertTrue(todayCell.label.contains("Bugun"))
        XCTAssertEqual(summary.label, "\(activeDays) kun o‘qildi · \(activeDays * 2) sahifa")
        app.buttons["vird.today"].tap()
        let done = app.buttons["vird.complete"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        done.tap()
        XCTAssertTrue(app.staticTexts["vird.today.complete"].waitForExistence(timeout: 5))
        XCTAssertTrue(shortfall.label.contains("4 kun") && shortfall.label.contains("8 sahifa"))
        XCTAssertTrue(progress.label.contains("10 / 604"))
        if !summary.isHittable { app.swipeUp() }
        XCTAssertEqual(summary.label, "\(activeDays + 1) kun o‘qildi · \(activeDays * 2 + 2) sahifa")
        XCTAssertTrue(todayCell.label.contains("2 sahifa"))
    }
}
