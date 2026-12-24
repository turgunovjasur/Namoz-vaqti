import XCTest
import CoreImage
import AVFAudio

final class HisobUITests: XCTestCase {
    func testHisobHeaderActions() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans", "-sampleDailyTotals"]
        app.launch()
        let report = app.buttons["Oy hisoboti"]
        let compare = app.buttons["hisob.compare"]
        let settings = app.buttons["Hisob sozlamalari"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        for action in [report, compare, settings] {
            XCTAssertTrue(action.isHittable)
            XCTAssertGreaterThanOrEqual(action.frame.width, 44)
            XCTAssertGreaterThanOrEqual(action.frame.height, 44)
            XCTAssertEqual(action.frame.midY, compare.frame.midY, accuracy: 1)
        }
        XCTAssertLessThanOrEqual(report.frame.maxX, compare.frame.minX + 1)
        XCTAssertLessThanOrEqual(compare.frame.maxX, settings.frame.minX + 1)
        XCTAssertEqual(compare.frame.midX - report.frame.midX, settings.frame.midX - compare.frame.midX, accuracy: 1)
        capture(app, "Hisob-header")
        report.tap()
        XCTAssertTrue(app.staticTexts["hisob.reportPeriod"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        compare.tap()
        XCTAssertTrue(app.buttons["hisob.compare.period.1"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        settings.tap()
        XCTAssertTrue(app.navigationBars["Hisob sozlamalari"].waitForExistence(timeout: 5))
    }

    func testComparisonShortcutsAndSwap() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans", "-sampleDailyTotals"]
        app.launch()
        func button(_ key: String) -> XCUIElement { app.buttons["hisob.compare." + key] }
        XCTAssertTrue(app.buttons["hisob.compare"].waitForExistence(timeout: 10))
        app.buttons["hisob.compare"].tap()
        XCTAssertTrue(button("recent.7").waitForExistence(timeout: 4))
        capture(app, "Taqqoslash-boshlash")
        for days in [7, 30] {
            button("recent.\(days)").tap()
            let a = button("period.1").label, b = button("period.2").label
            XCTAssertTrue(a.contains("\(days) kun") && b.contains("\(days) kun"))
            button("swap").tap()
            XCTAssertEqual(button("period.1").label, b.replacingOccurrences(of: "2-davr", with: "1-davr"))
            XCTAssertEqual(button("period.2").label, a.replacingOccurrences(of: "1-davr", with: "2-davr"))
            button("reset").tap()
            XCTAssertFalse(button("swap").exists)
        }
    }

    func testComparisonCalendarWeekdayAlignment() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans", "-sampleDailyTotals"]
        app.launch()
        let compare = app.buttons["hisob.compare"]
        XCTAssertTrue(compare.waitForExistence(timeout: 10))
        compare.tap()
        app.buttons["hisob.compare.period.1"].tap()
        XCTAssertTrue(app.buttons["hisob.compare.day.1"].waitForExistence(timeout: 5))

        let calendar = Calendar(identifier: .gregorian)
        let weekdays = ["Du", "Se", "Ch", "Pa", "Ju", "Sh", "Ya"]
        var month = try XCTUnwrap(calendar.dateInterval(of: .month, for: Date())?.start)
        // A single snapshot per month keeps all geometry checks on the same rendered frame.
        for index in 0..<12 {
            if index > 0 {
                app.buttons["Oldingi oy"].tap()
                month = try XCTUnwrap(calendar.date(byAdding: .month, value: -1, to: month))
            }
            let label = "\(calendar.component(.year, from: month))-\(calendar.component(.month, from: month))"
            capture(app, "Kalendar-" + label)
            var headers = [String: CGFloat]()
            var days = [Int: CGRect]()
            func collect(_ item: XCUIElementSnapshot) {
                if item.elementType == .staticText && weekdays.contains(item.label) {
                    headers[item.label] = item.frame.midX
                }
                if item.elementType == .button, item.identifier.hasPrefix("hisob.compare.day."),
                   let number = Int(item.identifier.split(separator: ".").last ?? "") {
                    XCTAssertNil(days.updateValue(item.frame, forKey: number), "\(label) duplicate \(number)")
                }
                item.children.forEach(collect)
            }
            collect(try app.snapshot())
            let expected = try XCTUnwrap(calendar.range(of: .day, in: .month, for: month))
            XCTAssertEqual(days.keys.sorted(), Array(expected), label)
            var previous: CGRect?
            for number in expected {
                let date = try XCTUnwrap(calendar.date(byAdding: .day, value: number - 1, to: month))
                let weekday = (calendar.component(.weekday, from: date) + 5) % 7
                let frame = try XCTUnwrap(days[number])
                let x = try XCTUnwrap(headers[weekdays[weekday]])
                XCTAssertEqual(frame.midX, x, accuracy: 2, "\(label)-\(number) should be under \(weekdays[weekday])")
                if let previous {
                    if weekday == 0 { XCTAssertGreaterThan(frame.midY, previous.midY, label) }
                    else { XCTAssertEqual(frame.midY, previous.midY, accuracy: 2, label) }
                }
                previous = frame
            }
        }
    }

    func testCompareIndependentDateRanges() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans", "-sampleDailyTotals"]
        app.launch()
        func button(_ key: String) -> XCUIElement {
            app.buttons["hisob.compare." + key]
        }
        func choose(_ period: Int, _ from: Int, _ through: Int) {
            let open = button("period.\(period)")
            XCTAssertTrue(open.waitForExistence(timeout: 5))
            open.coordinate(withNormalizedOffset: .init(dx: 0.6, dy: 0.5)).tap()
            let start = button("day.\(from)")
            XCTAssertTrue(start.waitForExistence(timeout: 4))
            start.tap()
            XCTAssertFalse(button("apply").isEnabled)
            XCTAssertFalse(button("day.\(from - 1)").isEnabled)
            button("day.\(through)").tap()
            XCTAssertTrue(button("apply").isEnabled)
            if period == 2 { capture(app, "Taqqoslash-sanalar") }
            button("apply").tap()
        }
        let compare = app.buttons["hisob.compare"]
        XCTAssertTrue(compare.waitForExistence(timeout: 10))
        compare.tap()
        choose(1, 5, 6)
        XCTAssertFalse(button("income").exists)
        choose(2, 7, 8)
        XCTAssertTrue(button("income").waitForExistence(timeout: 5))
        XCTAssertTrue(button("income").isSelected)
        XCTAssertTrue(button("category.income.gift").label.contains("−100%"))
        XCTAssertTrue(button("category.income.salary").label.contains("Yangi"))
        capture(app, "Taqqoslash-kirim")
        button("swap").tap()
        XCTAssertTrue(button("category.income.salary").label.contains("−100%"))
        XCTAssertTrue(button("category.income.gift").label.contains("Yangi"))
        button("swap").tap()
        button("expense").tap()
        let shopping = button("category.expense.shopping")
        XCTAssertTrue(shopping.label.contains("+100%"), shopping.label)
        XCTAssertTrue(shopping.label.contains("+125 000"), shopping.label)
        capture(app, "Taqqoslash-chiqim")
        shopping.tap()
        XCTAssertTrue(app.navigationBars["Xarid"].waitForExistence(timeout: 4))
        XCTAssertEqual(app.staticTexts.matching(identifier: "Bozor").count, 2)
        capture(app, "Taqqoslash-xarid")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(button("expense").isSelected)
        button("period.2").tap()
        button("day.5").tap()
        app.buttons["Yopish"].tap()
        XCTAssertTrue(shopping.label.contains("+100%"))
        choose(2, 6, 6)
        XCTAssertTrue(button("expense").isSelected)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '1 kun ikkala'")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Kunlik o‘rtacha chiqim'")).firstMatch.exists)
        capture(app, "Taqqoslash-kunlik")
        XCTAssertTrue(shopping.label.contains("125 000 → 125 000"), shopping.label)
        XCTAssertTrue(shopping.label.contains("0%"), shopping.label)
    }

    @available(iOS 18.0, *)
    func testVoiceOptInPersistsWithoutAccessCode() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launch()
        func openSettings() {
            let settings = app.buttons["Hisob sozlamalari"]
            XCTAssertTrue(settings.waitForExistence(timeout: 8))
            settings.tap()
        }
        openSettings()
        let toggle = app.switches["hisob.voice.enabled"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let switchPoint = toggle.coordinate(withNormalizedOffset: .init(dx: 0.94, dy: 0.5))
        if toggle.value as? String == "1" { switchPoint.tap() }
        let automatic = app.buttons["hisob.voice.mode.automatic"]
        let manual = app.buttons["hisob.voice.mode.recordOnly"]
        XCTAssertFalse(automatic.exists)
        XCTAssertFalse(manual.exists)
        XCTAssertFalse(app.buttons["Ovoz yozishni boshlash"].exists)
        switchPoint.tap()
        let prompt = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        let prompted = prompt.waitForExistence(timeout: 2)
        if prompted { prompt.buttons.element(boundBy: 0).tap() }
        defer {
            if prompted { app.resetAuthorizationStatus(for: .microphone) }
        }
        XCTAssertEqual(toggle.value as? String, "1")
        XCTAssertTrue(app.buttons["Ovoz yozishni boshlash"].exists)
        automatic.tap()
        XCTAssertTrue(automatic.isSelected)
        XCTAssertFalse(manual.isSelected)
        manual.tap()
        XCTAssertTrue(manual.isSelected)
        XCTAssertFalse(automatic.isSelected)
        capture(app, "Hisob-ovoz-faqat-yozib-olish")
        XCTAssertFalse(app.secureTextFields.firstMatch.exists)
        app.terminate()
        app.launch()
        openSettings()
        XCTAssertTrue(manual.isSelected)
        XCTAssertFalse(automatic.isSelected)
        automatic.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        switchPoint.tap()
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertFalse(app.buttons["Ovoz yozishni boshlash"].exists)
    }

    private func voiceAudioFixture() throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let audio = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 24000, AVNumberOfChannelsKey: 1])
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 72000))
            buffer.frameLength = buffer.frameCapacity
            buffer.floatChannelData?[0].initialize(repeating: 0, count: Int(buffer.frameLength))
            try audio.write(from: buffer)
        }
        return try Data(contentsOf: url).base64EncodedString()
    }

    @available(iOS 18.0, *)
    func testReviewOriginalVoiceAndConfirmOnce() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launchEnvironment["HISOB_TEST_VOICE_AUDIO"] = try voiceAudioFixture()
        app.launch()
        let inbox = app.buttons["hisob.voice.inbox"]
        XCTAssertTrue(inbox.waitForExistence(timeout: 8))
        inbox.tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.voice.row.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        XCTAssertTrue(row.label.contains("Somsa, Choy"))
        XCTAssertTrue(row.label.contains("25 000"))
        row.tap()
        let play = app.buttons["hisob.voice.originalAudio"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.tap()
        let playing = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Pauza"), object: play)
        XCTAssertEqual(XCTWaiter.wait(for: [playing], timeout: 2), .completed)
        XCTAssertTrue(app.staticTexts["Somsaga 20 ming, choyga 5 ming."].exists)
        capture(app, "Hisob-ovoz-asl-audio")
        let amount = app.textFields["hisob.voice.amount"]
        XCTAssertEqual(amount.value as? String, "25 000")
        amount.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        amount.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + "24000")
        XCTAssertEqual(amount.value as? String, "24 000")
        app.buttons["Yopish"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        XCTAssertTrue(row.label.contains("24 000"))
        row.tap()
        app.buttons["hisob.voice.confirm"].tap()
        XCTAssertTrue(app.staticTexts["Qoralamalar yo‘q"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["hisob.voice.success"].firstMatch.exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertEqual(app.staticTexts["hisob.balance"].label, "-24 000 so‘m")
    }

    @available(iOS 18.0, *)
    func testConfirmSelectedVoiceDraftsLeavesOtherAudio() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launchEnvironment["HISOB_TEST_VOICE_AUDIO"] = try voiceAudioFixture()
        app.launchEnvironment["HISOB_TEST_VOICE_BATCH"] = "1"
        app.launch()
        let inbox = app.buttons["hisob.voice.inbox"]
        XCTAssertTrue(inbox.waitForExistence(timeout: 8))
        inbox.tap()
        XCTAssertFalse(app.buttons["Tanlash"].exists)
        let draftRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.voice.row.'"))
        let first = draftRows.matching(NSPredicate(format: "label CONTAINS '25 000'")).firstMatch
        let second = draftRows.matching(NSPredicate(format: "label CONTAINS '15 000'")).firstMatch
        first.press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["Bekor qilish"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["hisob.voice.originalAudio"].exists)
        second.tap()
        let confirm = app.buttons["hisob.voice.confirmSelected"]
        XCTAssertTrue(confirm.exists)
        XCTAssertEqual(confirm.label, "Tasdiqlash (2)")
        XCTAssertTrue(app.staticTexts["2 ta chiqim · 40 000 so‘m"].exists)
        capture(app, "Hisob-ovoz-guruhli-tasdiq")
        confirm.tap()
        let success = app.descendants(matching: .any)["hisob.voice.success"].firstMatch
        XCTAssertTrue(success.waitForExistence(timeout: 4))
        XCTAssertTrue(success.label.contains("2 ta yozuv hisobga qo‘shildi"))
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.voice.row.'"))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("Audio saqlandi"))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertEqual(app.staticTexts["hisob.balance"].label, "-40 000 so‘m")
        XCTAssertTrue(inbox.label.contains("1 ta"))
    }

    @available(iOS 18.0, *)
    func testAnalyzeSelectedAudioThenConfirm() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans", "-hisob.voice.enabled", "YES", "-hisob.voice.mode", "recordOnly"]
        app.launchEnvironment["HISOB_TEST_VOICE_AUDIO"] = try voiceAudioFixture()
        app.launchEnvironment["HISOB_TEST_VOICE_RAW_BATCH"] = "1"
        app.launch()
        let inbox = app.buttons["hisob.voice.inbox"]
        XCTAssertTrue(inbox.waitForExistence(timeout: 8))
        inbox.tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.voice.row.'"))
        XCTAssertEqual(rows.count, 3)
        XCTAssertTrue(rows.allElementsBoundByIndex.allSatisfy { $0.label.contains("Audio saqlandi") })
        rows.element(boundBy: 0).press(forDuration: 0.8)
        rows.element(boundBy: 1).tap()
        let analyze = app.buttons["hisob.voice.analyzeSelected"]
        XCTAssertEqual(analyze.label, "AI bilan tahlil qilish (2)")
        analyze.tap()
        let confirm = app.buttons["hisob.voice.confirmSelected"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 7))
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("20 000"))
        XCTAssertTrue(rows.element(boundBy: 1).label.contains("20 000"))
        XCTAssertTrue(rows.element(boundBy: 2).label.contains("Audio saqlandi"))
        confirm.tap()
        XCTAssertTrue(app.descendants(matching: .any)["hisob.voice.success"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("Audio saqlandi"))

        rows.firstMatch.tap()
        let one = app.buttons["hisob.voice.analyze"]
        XCTAssertTrue(one.waitForExistence(timeout: 4))
        XCTAssertFalse(app.textFields["hisob.voice.amount"].exists)
        XCTAssertFalse(app.buttons["hisob.voice.confirm"].exists)
        XCTAssertFalse(app.buttons["Sana"].exists)
        XCTAssertTrue(app.buttons["hisob.voice.originalAudio"].exists)
        one.tap()
        let analyzed = app.textFields["hisob.voice.amount"]
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "20 000"), object: analyzed)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 7), .completed)
        app.buttons["hisob.voice.confirm"].tap()
        XCTAssertTrue(app.staticTexts["Qoralamalar yo‘q"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertEqual(app.staticTexts["hisob.balance"].label, "-60 000 so‘m")
        XCTAssertFalse(inbox.exists)
    }

    func testPlannedExpenseConfirmationFromHistory() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launch()
        let plannedHistory = app.buttons["hisob.plannedHistory"]
        let plannedAmount = app.staticTexts["hisob.plannedAmount"]
        let balance = app.staticTexts["hisob.balance"]
        XCTAssertTrue(balance.waitForExistence(timeout: 5))
        XCTAssertFalse(plannedHistory.exists)
        XCTAssertFalse(plannedAmount.exists)
        app.buttons["hisob.add"].tap()
        let amount = app.textFields["hisob.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("1500000")
        app.buttons["hisob.dismissKeyboard"].tap()
        let dateSection = app.buttons["hisob.expenseDateDisclosure"]
        let planning = app.switches["hisob.plan"].firstMatch
        XCTAssertFalse(planning.exists)
        dateSection.tap()
        XCTAssertEqual(planning.value as? String, "0")
        XCTAssertTrue(app.buttons["Chiqim sanasi"].exists)
        capture(app, "Sana-rejalashtirish-ochirilgan")
        let toggle = planning.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5))
        toggle.tap()
        let plannedDate = app.buttons["Rejadagi to‘lov sanasi"]
        plannedDate.tap()
        XCTAssertTrue(app.navigationBars["Rejadagi to‘lov sanasi"].buttons["Yopish"].exists)
        XCTAssertFalse(app.buttons["Tanlash"].exists)
        app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", ", 24-")).firstMatch.tap()
        let selectedDate = plannedDate.value as? String
        XCTAssertTrue(selectedDate?.contains("24-") == true)
        toggle.tap()
        XCTAssertEqual(app.buttons["Chiqim sanasi"].value as? String, selectedDate)
        toggle.tap()
        capture(app, "Sana-rejalashtirish-yoqilgan")
        dateSection.tap()
        XCTAssertFalse(planning.exists)
        XCTAssertEqual(dateSection.label, "Rejadagi to‘lov sanasi")
        XCTAssertEqual(dateSection.value as? String, selectedDate)
        app.buttons["hisob.save"].tap()
        XCTAssertTrue(plannedAmount.waitForExistence(timeout: 5))
        XCTAssertEqual(plannedAmount.label, "1 500 000 so‘m")
        XCTAssertEqual(balance.frame.minX, plannedAmount.frame.minX, accuracy: 1)
        plannedHistory.tap()
        let plannedTotal = app.descendants(matching: .any)["hisob.plannedTotal"].firstMatch
        XCTAssertTrue(plannedTotal.waitForExistence(timeout: 5))
        XCTAssertEqual(plannedTotal.label, "1 ta reja")
        XCTAssertEqual(plannedTotal.value as? String, "1 500 000 so‘m")
        capture(app, "Maket-rejalashtirilgan-tarix")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let history = app.buttons["Yozuvlar tarixi"]
        if !history.isHittable { app.swipeUp() }
        history.tap()
        XCTAssertFalse(app.buttons["hisob.plannedExpenses"].exists)
        let plan = app.buttons.containing(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Rejalashtirilgan", "1 500 000")).firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 5))
        plan.tap()
        XCTAssertTrue(app.navigationBars["Chiqim rejasi"].exists)
        XCTAssertTrue(app.buttons["Rejani o‘chirish"].exists)
        capture(app, "Maket-chiqim-rejasi")
        let note = app.textFields["Izoh"].exists ? app.textFields["Izoh"] : app.textViews["Izoh"]
        note.tap()
        note.typeText("Kommunal")
        app.buttons["hisob.save"].tap()
        XCTAssertTrue(plan.waitForExistence(timeout: 5))
        XCTAssertTrue(plan.label.contains("Kommunal"))
        let badgeFrame = plan.staticTexts["Rejalashtirilgan"].frame
        let amountFrame = plan.staticTexts["−1 500 000 so‘m"].frame
        XCTAssertLessThan(badgeFrame.maxX, amountFrame.minX)
        XCTAssertEqual(badgeFrame.midY, amountFrame.midY, accuracy: 2)
        plan.tap()
        amount.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        amount.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10) + "1300000")
        app.buttons["hisob.dismissKeyboard"].tap()
        let paymentDate = app.buttons["To‘langan sana"]
        paymentDate.tap()
        let paymentHeader = app.navigationBars["To‘langan sana"]
        XCTAssertTrue(paymentHeader.buttons["Yopish"].isHittable)
        paymentHeader.buttons["Yopish"].tap()
        paymentDate.tap()
        app.collectionViews.buttons.matching(NSPredicate(format: "selected == true")).firstMatch.tap()
        XCTAssertTrue(paymentHeader.waitForNonExistence(timeout: 3))
        app.buttons["hisob.confirmPlanned"].tap()
        let paid = app.buttons.containing(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Kommunal", "1 300 000")).firstMatch
        XCTAssertTrue(paid.waitForExistence(timeout: 5))
        XCTAssertFalse(paid.label.contains("Rejalashtirilgan"))
        XCTAssertFalse(paid.label.contains("To‘langan"))
        XCTAssertFalse(plan.exists)
        XCTAssertEqual(app.staticTexts["hisob.total.expense"].label, "1 300 000 so‘m")
        paid.tap()
        XCTAssertTrue(app.navigationBars["Yozuvni tahrirlash"].exists)
        XCTAssertFalse(app.buttons["hisob.confirmPlanned"].exists)
        app.buttons["Yopish"].tap()
        app.navigationBars["Yozuvlar tarixi"].buttons.firstMatch.tap()
        XCTAssertTrue(balance.waitForExistence(timeout: 5))
        XCTAssertFalse(plannedHistory.exists)
        XCTAssertFalse(plannedAmount.exists)
    }

    func testSummaryColumnsStayAlignedAcrossMonths() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launch()
        let income = app.staticTexts["Kirim"]
        let expense = app.staticTexts["Chiqim"]
        XCTAssertTrue(expense.waitForExistence(timeout: 5))
        for index in 0..<2 {
            XCTAssertEqual(income.frame.midY, expense.frame.midY, accuracy: 2)
            XCTAssertTrue(app.staticTexts["hisob.available"].exists)
            capture(app, "Sarflash-mumkin-\(index)")
            if index == 0 { app.buttons["Keyingi oy"].tap() }
        }
    }

    func testLastEntryScrollsAboveFloatingAddButton() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans", "-sampleDailyTotals", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launch()
        let add = app.buttons["hisob.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertEqual(add.label, "Yozuv qo‘shish")
        XCTAssertEqual(add.frame.width, 48, accuracy: 1)
        XCTAssertEqual(add.frame.maxX, app.frame.maxX - 16, accuracy: 1)
        let initialY = add.frame.minY
        app.swipeUp()
        let last = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Bozor")).firstMatch
        XCTAssertTrue(last.isHittable)
        XCTAssertLessThanOrEqual(last.frame.maxY, add.frame.minY)
        XCTAssertEqual(add.frame.minY, initialY, accuracy: 1)
        XCTAssertTrue(add.isHittable)
    }

    func testCategorySelectionAfterTypingAmount() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let tab = app.tabBars.buttons["Hisob"]
        if tab.exists { tab.tap() }
        app.buttons["hisob.add"].tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        app.typeText("45000")
        let closeKeyboard = app.buttons["hisob.dismissKeyboard"]
        XCTAssertTrue(closeKeyboard.waitForExistence(timeout: 3))
        closeKeyboard.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 3))
        app.textFields["hisob.amount"].tap()
        XCTAssertTrue(keyboard.keys["1"].waitForExistence(timeout: 3))
        let picker = app.buttons["hisob.categoryPicker"]
        picker.tap()
        let loan = app.buttons["Qarz"].firstMatch
        XCTAssertTrue(loan.waitForExistence(timeout: 5))
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 3))
        XCTAssertTrue(loan.isHittable)
        loan.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue(picker.label.contains("Qarz"))
        XCTAssertEqual(app.textFields["hisob.amount"].value as? String, "45 000")
        app.buttons["Yopish"].tap()
    }

    func testBalanceAndCategoryKeyboards() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Hisob"].tap()
        let add = app.buttons["hisob.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertEqual(add.frame.height, 48, accuracy: 1)
        let settings = app.buttons["Hisob sozlamalari"]
        XCTAssertGreaterThanOrEqual(settings.frame.width, 44)
        settings.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertFalse(keyboard.exists)
        let opening = app.textFields["hisob.opening"]
        let row = app.cells.containing(.textField, identifier: "hisob.opening").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.frame.height, 44, accuracy: 1)
        capture(app, "Hisob-ixcham-summa")
        opening.tap()
        XCTAssertTrue(keyboard.keys["1"].waitForExistence(timeout: 5))
        let minus = keyboard.keys["-"]
        XCTAssertTrue(minus.exists)
        opening.typeKey("a", modifierFlags: .command)
        opening.typeText("-20000")
        XCTAssertEqual(opening.value as? String, "-20 000")
        app.buttons["hisob.settings.dismissKeyboard"].tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 3))
        opening.tap()
        app.buttons["Kategoriya qo‘shish"].tap()
        let field = app.textFields["Kategoriya nomi"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Sinov\n")
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 3))
        XCTAssertEqual(field.value as? String, "Sinov")
        app.buttons["Yopish"].firstMatch.tap()
        XCTAssertTrue(opening.waitForExistence(timeout: 5))
        XCTAssertFalse(keyboard.exists)
    }

    func testEntrySwitchesKeyboardAndAppliesCalendarSelection() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Hisob"].tap()
        app.buttons["hisob.add"].tap()
        let keyboard = app.keyboards.firstMatch
        let amount = app.textFields["hisob.amount"]
        amount.tap()
        XCTAssertTrue(keyboard.keys["1"].waitForExistence(timeout: 5))
        amount.typeText("45000")
        let note = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Izoh")).firstMatch
        // The padding above the text is also part of the note row's tap target.
        note.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: -5)).tap()
        XCTAssertTrue(keyboard.keys.matching(NSPredicate(format: "label IN %@", ["a", "A"])).firstMatch.waitForExistence(timeout: 3))
        app.typeText("Test")
        XCTAssertEqual(note.value as? String, "Test")
        XCTAssertEqual(amount.value as? String, "45 000")
        let dateSection = app.buttons["hisob.expenseDateDisclosure"]
        let originalDate = dateSection.value as? String
        dateSection.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        let date = app.buttons["Chiqim sanasi"]
        date.tap()
        let nextMonth = app.buttons["DatePicker.NextMonth"]
        let days = app.collectionViews.buttons
        let selected = days.matching(NSPredicate(format: "selected == true")).firstMatch
        XCTAssertTrue(selected.waitForExistence(timeout: 3))
        capture(app, "Hisob-chiqim-kalendari")
        selected.tap()
        XCTAssertTrue(nextMonth.waitForNonExistence(timeout: 3))
        XCTAssertEqual(date.value as? String, originalDate)
        date.tap()
        nextMonth.tap()
        let monthAndYear = (app.buttons["DatePicker.Show"].value as? String)?.components(separatedBy: ", ")
        let twelfth = days.matching(NSPredicate(format: "label CONTAINS %@", ", 12-")).firstMatch
        XCTAssertTrue(twelfth.waitForExistence(timeout: 3))
        twelfth.tap()
        XCTAssertTrue(nextMonth.waitForNonExistence(timeout: 3))
        XCTAssertEqual(monthAndYear?.count, 2)
        if let month = monthAndYear?.first, let year = monthAndYear?.last {
            XCTAssertEqual(date.value as? String, year + "-yil 12-" + month)
        }
        XCTAssertEqual(note.value as? String, "Test")
        app.buttons["Yopish"].tap()
    }

    func testBalanceColumnAndOverviewMonthInfo() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans", "-sampleDailyTotals"]
        app.launch()
        let balance = app.staticTexts["hisob.balance"]
        XCTAssertTrue(balance.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["hisob.plannedHistory"].exists)
        XCTAssertFalse(app.staticTexts["Rejalashtirilgan chiqim"].exists)
        capture(app, "Hisob-summalar")
        let period = app.staticTexts["hisob.month"]
        let initialMonth = period.label
        XCTAssertFalse(app.buttons["hisob.month"].exists)
        period.tap()
        XCTAssertFalse(app.navigationBars["Filtrlar"].exists)
        XCTAssertEqual(period.label, initialMonth)

        let amounts = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "+", "−"))
        let overviewAmounts = amounts.allElementsBoundByIndex.map(\.label)
        app.buttons["Yozuvlar tarixi"].tap()
        XCTAssertTrue(app.navigationBars["Yozuvlar tarixi"].waitForExistence(timeout: 5))
        XCTAssertTrue(period.waitForNonExistence(timeout: 5))
        app.buttons["hisob.historyFilters"].tap()
        let header = app.navigationBars["Filtrlar"]
        XCTAssertTrue(header.waitForExistence(timeout: 3))
        let reset = header.buttons["Tozalash"]
        let apply = header.buttons["Qo‘llash"]
        let title = header.staticTexts["Filtrlar"].firstMatch
        XCTAssertTrue(reset.exists && apply.isHittable)
        XCTAssertLessThan(reset.frame.maxX, title.frame.minX)
        XCTAssertGreaterThan(apply.frame.minX, title.frame.maxX)
        XCTAssertEqual(app.buttons.matching(identifier: "Qo‘llash").count, 1)
        let category = app.buttons["hisob.chooseFilterCategory"]
        XCTAssertTrue(category.waitForExistence(timeout: 3))
        category.tap()
        app.buttons["hisob.filterCategory.expense.food"].tap()
        app.buttons["Qo‘llash"].tap()
        XCTAssertTrue(app.buttons["Filtrlarni tozalash: Ovqat"].exists)
        app.navigationBars["Yozuvlar tarixi"].buttons.firstMatch.tap()
        XCTAssertEqual(amounts.allElementsBoundByIndex.map(\.label), overviewAmounts)
        period.tap()
        XCTAssertFalse(header.exists)
        XCTAssertEqual(period.label, initialMonth)
    }

    func testHistoryToolbarFiltersMultipleCategories() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launch()
        app.buttons["Yozuvlar tarixi"].tap()

        let filters = app.buttons["hisob.historyFilters"]
        let category = app.buttons["hisob.chooseFilterCategory"]
        let food = app.buttons["hisob.filterCategory.expense.food"]
        let transport = app.buttons["hisob.filterCategory.expense.transport"]
        let salary = app.buttons["hisob.filterCategory.income.salary"]
        let apply = app.buttons["Qo‘llash"]

        filters.tap()
        category.tap()
        food.tap()
        transport.tap()
        XCTAssertTrue(food.isSelected && transport.isSelected)
        capture(app, "Tarix-davr-kategoriyalari")
        apply.tap()
        let chip = app.buttons["Filtrlarni tozalash: 2 ta kategoriya"]
        XCTAssertTrue(chip.exists)
        let emptyCard = app.otherElements["hisob.historyEmpty"]
        XCTAssertTrue(emptyCard.exists)
        XCTAssertGreaterThanOrEqual(emptyCard.frame.minY - chip.frame.maxY, 11.5)
        capture(app, "Tarix-bosh-natija-oraliq")

        filters.tap()
        app.buttons["hisob.choosePeriod"].tap()
        app.buttons["Barcha davrlar"].tap()
        category.tap()
        XCTAssertTrue(food.isSelected && transport.isSelected)
        capture(app, "Tarix-filtr-kategoriyalari")
        transport.tap()
        salary.tap()
        category.tap()
        app.buttons["hisob.direction"].tap()
        app.buttons["Chiqim"].tap()
        XCTAssertFalse(app.buttons["Kirim"].exists)
        XCTAssertEqual(app.buttons["hisob.direction"].value as? String, "Chiqim")
        category.tap()
        XCTAssertTrue(food.isSelected)
        XCTAssertFalse(transport.isSelected)
        XCTAssertFalse(salary.exists)
        apply.tap()
        XCTAssertTrue(app.buttons["Filtrlarni tozalash: Barcha davrlar · Chiqim · Ovqat"].exists)

        filters.tap()
        category.tap()
        XCTAssertTrue(food.isSelected)
        XCTAssertFalse(transport.isSelected)
        XCTAssertFalse(salary.exists)
        app.buttons["Tozalash"].tap()
        XCTAssertTrue(app.navigationBars["Filtrlar"].waitForNonExistence(timeout: 3))
        filters.tap()
        category.tap()
        XCTAssertTrue(app.buttons["hisob.filterCategory.all"].isSelected)
        XCTAssertFalse(food.isSelected)
        apply.tap()
    }

    func testIncomeAndExpenseReportsWithoutTrends() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans", "-sampleDailyTotals"]
        app.launch()
        app.buttons["Oy hisoboti"].tap()
        func checkReportLayout() {
            let period = app.staticTexts["hisob.reportPeriod"]
            let summary = app.buttons["hisob.reportDirection.income"]
            let category = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.reportCategory.'")).firstMatch
            XCTAssertGreaterThan(summary.frame.minY, period.frame.maxY)
            XCTAssertLessThan(summary.frame.maxY, category.frame.minY)
            XCTAssertFalse(app.descendants(matching: .any)["hisob.reportChart"].firstMatch.exists)
            XCTAssertFalse(app.buttons["hisob.reportMetric"].exists)
            for unit in ["Kun", "Hafta", "Oy"] {
                XCTAssertFalse(app.buttons["hisob.reportInterval." + unit].exists)
            }
        }
        let transport = app.buttons["hisob.reportChange.expense.transport"]
        XCTAssertTrue(transport.waitForExistence(timeout: 5))
        func checkAmount(_ row: XCUIElement, _ amount: String) {
            let label = row.label
            XCTAssertEqual(label.components(separatedBy: amount).count, 2, label)
            for comparison in ["Oldingi davrda", "→", "%", "+", "−"] {
                XCTAssertFalse(label.contains(comparison), label)
            }
        }
        checkAmount(transport, "101,5 ming")
        checkReportLayout()
        capture(app, "Davr-chiqim")
        app.buttons["Keyingi davr"].tap()
        XCTAssertTrue(app.staticTexts["Bu davrda to‘langan chiqim yo‘q."].waitForExistence(timeout: 3))
        checkAmount(transport, "0 so‘m")
        XCTAssertFalse(transport.label.contains("101,5 ming"))
        app.buttons["Oldingi davr"].tap()
        app.buttons["hisob.reportDirection.income"].tap()
        XCTAssertTrue(app.buttons["hisob.reportCategory.income.salary"].waitForExistence(timeout: 5))
        checkAmount(app.buttons["hisob.reportChange.income.salary"], "1,5 mln")
        checkAmount(app.buttons["hisob.reportChange.income.extra"], "≈ 15,77 ming")
        checkReportLayout()
        capture(app, "Davr-kirim")
        app.buttons["hisob.reportDirection.expense"].tap()
        XCTAssertTrue(transport.waitForExistence(timeout: 3))
        checkReportLayout()
        app.buttons["Oldingi davr"].tap()
        XCTAssertTrue(app.staticTexts["Bu davrda to‘langan chiqim yo‘q."].waitForExistence(timeout: 3))
        app.buttons["Keyingi davr"].tap()
        XCTAssertTrue(transport.waitForExistence(timeout: 3))
        checkReportLayout()
        let other = app.buttons["hisob.reportChange.expense.other"]
        let total = app.staticTexts["hisob.reportCategoryAmount"]
        XCTAssertFalse(total.exists)
        checkAmount(transport, "101,5 ming")
        transport.tap()
        XCTAssertEqual(total.label, "101 500 so‘m")
        XCTAssertGreaterThan(total.frame.minY, transport.frame.maxY)
        XCTAssertLessThan(total.frame.maxY, other.frame.minY)
        capture(app, "Davr-ochiq-qator")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Avtobus")).firstMatch.isHittable)
        transport.tap()
        XCTAssertFalse(total.exists)
        transport.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Avtobus")).firstMatch.tap()
        XCTAssertTrue(app.textFields["hisob.amount"].waitForExistence(timeout: 4))
    }

    func testReportCategorySelectionKeepsSharesAndShowsMatchingEntries() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launch()

        func add(_ amount: String, note: String, category: String? = nil) {
            app.buttons["hisob.add"].tap()
            if let category {
                app.buttons["hisob.categoryPicker"].tap()
                app.buttons[category].tap()
            }
            let field = app.textFields["hisob.amount"]
            field.tap()
            field.typeText(amount)
            let noteField = app.textFields["Izoh"].exists ? app.textFields["Izoh"] : app.textViews["Izoh"]
            noteField.tap()
            noteField.typeText(note)
            app.buttons["hisob.save"].tap()
        }
        add("75000", note: "Tushlik sinovi")
        add("25000", note: "Avtobus sinovi", category: "Transport")

        app.buttons["Oy hisoboti"].tap()
        XCTAssertFalse(app.buttons["Hisobot filtrlari"].exists)
        XCTAssertTrue(app.buttons["Hisobotni ulashish"].exists)
        let food = app.buttons["hisob.reportCategory.expense.food"]
        let transport = app.buttons["hisob.reportCategory.expense.transport"]
        let lunch = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Tushlik sinovi")).firstMatch
        let bus = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Avtobus sinovi")).firstMatch
        XCTAssertFalse(food.isSelected)
        XCTAssertFalse(lunch.exists)
        food.tap()
        XCTAssertTrue(food.isSelected)
        XCTAssertTrue(lunch.label.contains("75 000 so‘m"))
        XCTAssertFalse(bus.exists)
        transport.tap()
        XCTAssertTrue(transport.isSelected)
        XCTAssertEqual(food.value as? String, "75%")
        XCTAssertEqual(transport.value as? String, "25%")
        XCTAssertTrue(bus.label.contains("25 000 so‘m"))
        XCTAssertFalse(lunch.exists)
        capture(app, "Hisobot-Transport")
        app.buttons["hisob.reportDirection.income"].tap()
        XCTAssertTrue(app.staticTexts["Bu davrda kirim yo‘q."].exists)
        XCTAssertFalse(transport.exists)
        app.buttons["hisob.reportDirection.expense"].tap()
        XCTAssertFalse(food.isSelected)
        XCTAssertFalse(lunch.exists)
    }

    func testHistoryShowsDailyTotalsForMatchingEntries() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewHisobHistory", "-sampleDailyTotals"]
        app.launch()
        let headers = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.day.'"))
        let totals = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.dayTotal.'"))
        let eighth = headers.element(boundBy: 0)
        XCTAssertTrue(eighth.waitForExistence(timeout: 8))
        XCTAssertTrue(eighth.identifier.hasSuffix("-08"))
        XCTAssertEqual(totals.count, 2)
        let first = totals.element(boundBy: 0)
        XCTAssertEqual(first.label, "Jami")
        XCTAssertTrue(first.identifier.hasSuffix("-08"))
        XCTAssertEqual(first.value as? String, "Kirim +15 772 so‘m, Chiqim −2 383 so‘m")
        let lastRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Xizmat haqi'")).firstMatch
        XCTAssertTrue(lastRow.exists)
        XCTAssertGreaterThanOrEqual(first.frame.minY, lastRow.frame.maxY)
        XCTAssertLessThan(first.frame.maxY, headers.element(boundBy: 1).frame.minY)
        XCTAssertEqual(totals.element(boundBy: 1).value as? String, "Kirim +1 500 000 so‘m, Chiqim −350 000 so‘m")
        capture(app, "Hisob-kunlik-jami")
        app.buttons["hisob.search"].tap()
        let search = app.textFields["hisob.searchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        search.typeText("Avtobus\n")
        XCTAssertEqual(headers.count, 1)
        XCTAssertEqual(totals.count, 0)
        XCTAssertEqual(app.staticTexts["hisob.total.income"].label, "0 so‘m")
        XCTAssertEqual(app.staticTexts["hisob.total.expense"].label, "1 500 so‘m")
    }

    func testDailyLoanTotalsAppearBelowOrdinaryTotals() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewHisobHistory", "-sampleDailyLoans"]
        app.launch()
        let elements = app.descendants(matching: .any)
        let ordinary = elements.matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.dayTotal.'"))
        let loans = elements.matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.dayLoanTotal.'"))
        let total = ordinary.firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 8))
        XCTAssertEqual(ordinary.count, 1)
        XCTAssertEqual(total.value as? String, "Kirim +1 000 000 so‘m, Chiqim −30 000 so‘m")
        XCTAssertEqual(loans.count, 2)
        let loan = loans.element(boundBy: 0)
        XCTAssertEqual(loan.label, "Jami qarz")
        XCTAssertTrue(loan.identifier.hasSuffix("-10"))
        XCTAssertEqual(loan.value as? String, "Berilgan qarz −2 000 000 so‘m")
        XCTAssertGreaterThanOrEqual(loan.frame.minY, total.frame.maxY)
        let nextDay = loans.element(boundBy: 1)
        XCTAssertTrue(nextDay.identifier.hasSuffix("-09"))
        XCTAssertEqual(nextDay.value as? String, "Olingan qarz +200 000 so‘m, Berilgan qarz −80 000 so‘m")
        capture(app, "Hisob-kunlik-qarz")
        app.buttons["hisob.search"].tap()
        let search = app.textFields["hisob.searchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        search.typeText("Tush\n")
        XCTAssertEqual(loans.count, 0)
        XCTAssertEqual(total.value as? String, "Kirim +1 000 000 so‘m, Chiqim −30 000 so‘m")
    }

    func testHistorySearchTotalsFollowAllMatchingDays() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewHisobHistory", "-sampleDailyTotals"]
        app.launch()
        let income = app.staticTexts["hisob.total.income"]
        let expense = app.staticTexts["hisob.total.expense"]
        XCTAssertTrue(income.waitForExistence(timeout: 8))
        func checkTotals(_ incoming: String, _ outgoing: String) {
            XCTAssertEqual(income.label, incoming + " so‘m")
            XCTAssertEqual(expense.label, outgoing + " so‘m")
        }
        checkTotals("2 315 772", "477 383")
        app.buttons["hisob.search"].tap()
        let search = app.textFields["hisob.searchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        search.typeText("k") // Keshbek on the 8th, Oylik and Taksi on the 7th.
        checkTotals("1 515 772", "100 000")
        let totals = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.dayTotal.'"))
        XCTAssertEqual(totals.count, 1)
        XCTAssertEqual(totals.firstMatch.value as? String, "Kirim +1 500 000 so‘m, Chiqim −100 000 so‘m")
        capture(app, "Hisob-qidiruv-jami")
        search.typeText("e")
        checkTotals("15 772", "0")
        XCTAssertEqual(totals.count, 0)
        search.typeText("x")
        XCTAssertTrue(app.staticTexts["Yozuv topilmadi"].waitForExistence(timeout: 3))
        checkTotals("0", "0")
        app.buttons["Qidiruvni tozalash"].tap()
        checkTotals("2 315 772", "477 383")
    }

    func testHistorySearchOpensAndRestoresList() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let tab = app.tabBars.buttons["Hisob"]
        if tab.exists { tab.tap() }
        app.buttons["Yozuvlar tarixi"].tap()
        let count = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "ta yozuv")).firstMatch
        let originalCount = count.label
        let field = app.textFields["hisob.searchField"]
        XCTAssertFalse(field.exists)
        let income = app.staticTexts["hisob.totalTitle.income"]
        let expense = app.staticTexts["hisob.total.expense"]
        XCTAssertTrue(income.waitForExistence(timeout: 3))
        capture(app, "Yozuvlar-tarixi")
        XCTAssertLessThan(income.frame.midY, expense.frame.midY)
        XCTAssertLessThan(count.frame.maxY, income.frame.minY)
        app.buttons["hisob.historyFilters"].tap()
        app.buttons["hisob.direction"].tap()
        app.buttons["Chiqim"].tap()
        XCTAssertFalse(app.buttons["Kirim"].exists)
        XCTAssertEqual(app.buttons["hisob.direction"].value as? String, "Chiqim")
        app.buttons["hisob.entryType"].tap()
        app.buttons["Rejalashtirilgan"].tap()
        XCTAssertFalse(app.buttons["Oddiy"].exists)
        XCTAssertEqual(app.buttons["hisob.entryType"].value as? String, "Rejalashtirilgan")
        capture(app, "Rejalashtirilgan-filtr-oynasi")
        app.navigationBars["Filtrlar"].buttons["Qo‘llash"].tap()
        capture(app, "Yozuvlar-tarixi-filtr-bilan")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Filtrlarni tozalash:")).firstMatch.tap()
        XCTAssertEqual(count.label, originalCount)
        app.buttons["hisob.search"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(field.frame.width, app.frame.width * 0.60)
        capture(app, "Hisob-qidiruv-maydoni")
        let query = UUID().uuidString
        field.typeText(query + "\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        XCTAssertEqual(field.value as? String, query)
        XCTAssertTrue(app.staticTexts["Yozuv topilmadi"].exists)
        XCTAssertEqual(count.label, "0 ta yozuv")
        capture(app, "Yozuvlar-qidiruvi")
        app.buttons["Bekor qilish"].tap()
        XCTAssertFalse(field.exists)
        XCTAssertTrue(app.buttons["hisob.search"].exists)
        XCTAssertEqual(count.label, originalCount)
    }

    func testBookDetailsPreserveSearchWithoutKeyboard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Nasihat"].tap()
        app.buttons["Manbalarni tanlash"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Riyozus")
        let result = app.buttons["Riyozus solihiyn, kitob haqida"]
        result.tap()
        XCTAssertTrue(app.navigationBars["Kitob haqida"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        app.buttons["Yopish"].tap()
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "Riyozus")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }

    func testOpenLoanBalancesAndRepayment() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launch()
        XCTAssertFalse(app.buttons["hisob.openLoans"].exists)
        app.buttons["Yozuvlar tarixi"].tap()
        XCTAssertFalse(app.buttons["hisob.openLoans"].exists)
        showAllSampleLoans(app)
        let ali = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Ali")).firstMatch
        let workshop = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Ustaxona uchun qarz")).firstMatch
        let dilnoza = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Dilnoza")).firstMatch
        XCTAssertTrue(ali.waitForExistence(timeout: 5))
        XCTAssertTrue(ali.label.contains("Qisman yopilgan"))
        XCTAssertTrue(workshop.label.contains("Ochiq"))
        XCTAssertTrue(dilnoza.label.contains("Ochiq"))
        XCTAssertTrue(app.staticTexts["3 ta yozuv"].exists)
        ali.tap()
        XCTAssertTrue(app.buttons["hisob.repay"].waitForExistence(timeout: 5))
        capture(app, "02-Qarz-tafsiloti")
        app.buttons["hisob.repay"].tap()
        XCTAssertTrue(app.textFields["hisob.amount"].waitForExistence(timeout: 5))
        app.typeText("50000")
        XCTAssertEqual(app.descendants(matching: .any)["hisob.repaymentPreview"].firstMatch.label, "To‘lovdan keyingi qarz: 100 000 so‘m")
        capture(app, "03-Qaytim")
        app.buttons["hisob.save"].tap()
        app.buttons["Yopish"].tap()
        XCTAssertTrue(ali.label.contains("Qisman yopilgan"))
        XCTAssertTrue(ali.label.contains("200 000 so‘m"))

        for (row, principal) in [(ali, "200 000 so‘m"), (workshop, "75 000 so‘m"), (dilnoza, "300 000 so‘m")] {
            row.tap()
            app.buttons["hisob.repay"].tap()
            app.buttons["hisob.fullRepayment"].tap()
            app.buttons["hisob.save"].tap()
            XCTAssertFalse(app.buttons["hisob.repay"].exists)
            XCTAssertEqual(app.staticTexts["hisob.loanSummaryAmount"].label, principal)
            let bar = app.navigationBars["Qarz"]
            let title = bar.staticTexts["Qarz"].firstMatch
            XCTAssertLessThan(bar.buttons["Yopish"].frame.maxX, title.frame.midX)
            XCTAssertLessThan(title.frame.midX, bar.buttons["Tahrirlash"].frame.minX)
            XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 6)
            app.buttons["Yopish"].tap()
            XCTAssertTrue(row.waitForExistence(timeout: 3))
            XCTAssertTrue(row.label.contains("Yopilgan"))
            XCTAssertTrue(row.label.contains(principal))
        }
        XCTAssertTrue(app.staticTexts["3 ta yozuv"].exists)
        XCTAssertEqual(app.staticTexts["hisob.total.expense"].label, "0 so‘m")
        XCTAssertEqual(app.staticTexts["hisob.total.income"].label, "0 so‘m")
    }

    private func showAllSampleLoans(_ app: XCUIApplication) {
        app.buttons["hisob.historyFilters"].tap()
        app.buttons["hisob.choosePeriod"].tap()
        app.buttons["Barcha davrlar"].tap()
        app.buttons["Qo‘llash"].tap()
    }

    func testOpenLoansWithLargeText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let history = app.buttons["Yozuvlar tarixi"]
        for _ in 0..<6 where !history.isHittable { app.swipeUp() }
        history.tap()
        showAllSampleLoans(app)
        let first = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Ali")).firstMatch
        for _ in 0..<6 where !first.exists || !first.isHittable { app.swipeUp() }
        XCTAssertTrue(first.isHittable)
        capture(app, "04-Katta-matn")
        first.tap()
        XCTAssertTrue(app.buttons["hisob.repay"].isHittable)
    }

    func testLoanRepaymentFromHistory() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Hisob"].tap()
        let add = app.buttons["hisob.add"]
        let save = app.buttons["hisob.save"]
        let amount = app.textFields["hisob.amount"]
        let balance = app.staticTexts["hisob.balance"]
        XCTAssertTrue(balance.waitForExistence(timeout: 5))
        if balance.label == "0 so‘m" {
            add.tap()
            app.buttons["Kirim"].tap()
            amount.tap()
            amount.typeText("1000000")
            save.tap()
        }
        let startingBalance = balance.label
        app.buttons["Yozuvlar tarixi"].tap()
        let expectedIncome = app.staticTexts["hisob.total.income"].label
        let expectedExpense = app.staticTexts["hisob.total.expense"].label
        app.navigationBars.buttons.element(boundBy: 0).tap()
        add.tap()
        amount.tap()
        amount.typeText("200000")
        app.buttons["hisob.categoryPicker"].tap()
        app.buttons["Qarz"].firstMatch.tap()
        let note = app.textFields["Izoh"].exists ? app.textFields["Izoh"] : app.textViews["Izoh"]
        note.tap()
        let name = "Ali"
        note.typeText(name)
        app.buttons["hisob.dismissKeyboard"].tap()
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        capture(app, "Qarz-berish")
        save.tap()
        let permission = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if permission.waitForExistence(timeout: 3) {
            let allow = permission.buttons["Allow"]
            if allow.exists { allow.tap() }
        }
        app.buttons["Yozuvlar tarixi"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let repayReady = NSPredicate(format: "hittable == true")
        expectation(for: repayReady, evaluatedWith: app.buttons["hisob.repay"])
        waitForExpectations(timeout: 5)
        capture(app, "Ochiq-qarz-tafsiloti")
        app.buttons["hisob.repay"].tap()
        amount.tap()
        amount.typeText("50000")
        XCTAssertEqual(app.descendants(matching: .any)["hisob.repaymentPreview"].firstMatch.label, "To‘lovdan keyingi qarz: 150 000 so‘m")
        app.buttons["hisob.dismissKeyboard"].tap()
        capture(app, "Qaytim-kiritish")
        save.tap()
        XCTAssertTrue(app.buttons["hisob.repay"].waitForExistence(timeout: 5))
        app.buttons["Yopish"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", name, "Qisman yopilgan")).firstMatch.exists)
        XCTAssertEqual(app.staticTexts["hisob.total.income"].label, expectedIncome)
        XCTAssertEqual(app.staticTexts["hisob.total.expense"].label, expectedExpense)
        capture(app, "Qarz-ochiq")
        row.tap()
        app.buttons["hisob.repay"].tap()
        app.buttons["hisob.fullRepayment"].tap()
        XCTAssertEqual(app.descendants(matching: .any)["hisob.repaymentPreview"].firstMatch.label, "Bu to‘lov bilan qarz to‘liq qaytariladi.")
        save.tap()
        XCTAssertTrue(app.buttons["Yopish"].waitForExistence(timeout: 5))
        app.buttons["Yopish"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", name, "Yopilgan")).firstMatch.exists)
        capture(app, "Qarz-yopilgan")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertEqual(balance.label, startingBalance)

        add.tap()
        app.buttons["Kirim"].tap()
        amount.tap()
        amount.typeText("100000")
        app.buttons["hisob.categoryPicker"].tap()
        app.buttons["Qarz"].firstMatch.tap()
        note.tap()
        note.typeText("Vali")
        save.tap()
        app.buttons["Yozuvlar tarixi"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Vali", "Ochiq")).firstMatch.tap()
        app.buttons["hisob.repay"].tap()
        XCTAssertEqual(app.descendants(matching: .any)["hisob.repaymentDirection"].firstMatch.label, "Men qaytargan pul")
        amount.tap()
        amount.typeText("100000")
        save.tap()
        app.buttons["Yopish"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Vali", "Yopilgan")).firstMatch.exists)
        XCTAssertEqual(app.staticTexts["hisob.total.income"].label, expectedIncome)
        XCTAssertEqual(app.staticTexts["hisob.total.expense"].label, expectedExpense)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertEqual(balance.label, startingBalance)
    }

    func testEntryFormsFocusFirstInputWhenOpened() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let keyboard = app.keyboards.firstMatch
        func captureKeyboard(_ name: String) {
            XCTAssertTrue(keyboard.keys.firstMatch.waitForExistence(timeout: 5))
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        app.tabBars.buttons["Hisob"].tap()
        app.buttons["hisob.add"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let ledgerSave = app.navigationBars.buttons["hisob.save"]
        XCTAssertTrue(ledgerSave.exists)
        XCTAssertFalse(ledgerSave.isEnabled)
        captureKeyboard("Yangi-yozuv-klaviatura")
        app.typeText("0")
        XCTAssertFalse(ledgerSave.isEnabled)
        app.typeText(XCUIKeyboardKey.delete.rawValue + "45000")
        XCTAssertTrue(ledgerSave.isEnabled)
        XCTAssertEqual(app.textFields["hisob.amount"].value as? String, "45 000")
        app.buttons["Yopish"].tap()
        app.buttons["Hisob sozlamalari"].tap()
        app.buttons["Kategoriya qo‘shish"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        app.typeText("Kitob")
        XCTAssertEqual(app.textFields["Kategoriya nomi"].value as? String, "Kitob")
        app.navigationBars["Yangi kategoriya"].buttons["Yopish"].tap()
        app.buttons["Yopish"].tap()
        app.tabBars.buttons["Eslatmalar"].tap()
        app.buttons["reminders.add"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let reminderSave = app.navigationBars.buttons["reminders.save"]
        XCTAssertFalse(reminderSave.isEnabled)
        XCTAssertEqual(app.navigationBars.buttons["reminders.editor.close"].label, "Yopish")
        captureKeyboard("Yangi-eslatma-klaviatura")
        app.typeText("Kitob")
        XCTAssertTrue(reminderSave.isEnabled)
        XCTAssertEqual(app.textFields["reminders.title"].value as? String, "Kitob")
        app.buttons["reminders.editor.close"].tap()
    }

    func testSelectedPeriodBalanceBreakdown() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Hisob"].tap()
        let balance = app.staticTexts["hisob.balance"]
        app.buttons["Umumiy qoldiq qanday hisoblanadi?"].tap()
        XCTAssertTrue(app.buttons["Yopish"].waitForExistence(timeout: 5))
        capture(app, "Umumiy-qoldiq-joriy-oy")
        app.buttons["Yopish"].tap()
        app.buttons["Oldingi oy"].tap()
        let expected = balance.label
        app.buttons["Umumiy qoldiq qanday hisoblanadi?"].tap()
        XCTAssertTrue(app.navigationBars["Umumiy qoldiq"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "holatiga")).firstMatch.exists)
        for label in ["Boshlang‘ich qoldiq", "Jami kirim", "Jami chiqim"] {
            XCTAssertTrue(app.staticTexts[label].exists)
        }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", expected)).firstMatch.exists)
        capture(app, "Hisob-Umumiy-qoldiq")
        app.buttons["Yopish"].tap()
        XCTAssertTrue(app.buttons["hisob.add"].isHittable)
        XCTAssertEqual(balance.label, expected)
    }

    func testSalaryFilterNamesTheMonthAndKeepsCalendarReportSeparate() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launch()
        app.buttons["Hisob sozlamalari"].tap()
        app.buttons["hisob.period.salary"].tap()
        app.buttons["Saqlash"].tap()

        let period = app.descendants(matching: .any).matching(identifier: "hisob.month").firstMatch
        XCTAssertTrue(period.isEnabled)
        XCTAssertEqual(period.value as? String, "Birinchi oylik tushumini kiriting")

        app.buttons["hisob.add"].tap()
        app.buttons["Kirim"].tap()
        app.textFields["hisob.amount"].tap()
        app.typeText("10000000")
        app.buttons["hisob.save"].tap()
        let month = period.label
        XCTAssertTrue(month.contains("oyligi"))
        let previous = app.buttons["Oldingi oy"]
        let next = app.buttons["Keyingi oy"]
        XCTAssertFalse(next.exists)

        app.buttons["hisob.add"].tap()
        app.buttons["Kirim"].tap()
        app.buttons["Oldingi oylik oyi"].tap()
        app.textFields["hisob.amount"].tap()
        app.typeText("1000000")
        app.buttons["hisob.save"].tap()
        previous.tap()
        XCTAssertNotEqual(period.label, month)
        let balance = app.staticTexts["hisob.balance"]
        // The fixture includes a 50 000 so‘m repayment recorded before the first salary.
        XCTAssertEqual(balance.label, "1 075 000 so‘m")
        app.buttons["Umumiy qoldiq qanday hisoblanadi?"].tap()
        XCTAssertTrue(app.navigationBars["Umumiy qoldiq"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 075 000 so‘m"].exists)
        app.buttons["Yopish"].tap()
        XCTAssertFalse(previous.exists)
        next.tap()
        XCTAssertEqual(period.label, month)
        XCTAssertEqual(balance.label, "11 075 000 so‘m")
        XCTAssertFalse(next.exists)
        XCTAssertFalse(app.buttons["hisob.month"].exists)
        period.tap()
        let header = app.navigationBars["Filtrlar"]
        XCTAssertFalse(header.exists)
        XCTAssertEqual(period.label, month)
        previous.tap()
        XCTAssertGreaterThanOrEqual(next.frame.width, 48)
        XCTAssertGreaterThanOrEqual(next.frame.height, 48)
        next.tap()

        app.buttons["Yozuvlar tarixi"].tap()
        func openHistoryMonths() {
            app.buttons["hisob.historyFilters"].tap()
            app.buttons["hisob.choosePeriod"].tap()
            app.buttons["Oylik"].tap()
        }
        openHistoryMonths()
        let cycleRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "hisob.salaryPeriod."))
        XCTAssertEqual(cycleRows.count, 2)
        let latest = cycleRows.element(boundBy: 0)
        let older = cycleRows.element(boundBy: 1)
        XCTAssertTrue(latest.isSelected)
        XCTAssertTrue(latest.label.contains(month))
        XCTAssertTrue(latest.label.contains("dan boshlab"))
        older.tap()
        XCTAssertFalse(older.exists)
        let grabber = header.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: -8))
        grabber.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)),
                      withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(header.waitForNonExistence(timeout: 3))
        openHistoryMonths()
        XCTAssertTrue(latest.isSelected)
        XCTAssertTrue(app.buttons["hisob.chooseFilterCategory"].exists)
        header.buttons["Tozalash"].tap()
        XCTAssertTrue(header.waitForNonExistence(timeout: 3))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["Davr hisoboti"].tap()
        let reportPeriod = app.staticTexts["hisob.reportPeriod"]
        XCTAssertTrue(reportPeriod.label.hasPrefix(month))
        XCTAssertFalse(app.buttons["Hisobot filtrlari"].exists)
        app.navigationBars["Davr hisoboti"].buttons.firstMatch.tap()
        XCTAssertEqual(period.label, month)

        app.buttons["hisob.add"].tap()
        app.textFields["hisob.amount"].tap()
        app.typeText("2000000")
        app.buttons["hisob.expenseDateDisclosure"].tap()
        app.buttons["Chiqim sanasi"].tap()
        app.buttons["DatePicker.NextMonth"].tap()
        app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", ", 2-")).firstMatch.tap()
        app.buttons["hisob.save"].tap()
        next.tap()
        XCTAssertNotEqual(period.label, month)
        XCTAssertTrue(app.staticTexts["−2 000 000"].exists)
        XCTAssertFalse(next.exists)
        previous.tap()
        XCTAssertEqual(period.label, month)

        app.buttons["hisob.add"].tap()
        app.buttons["Kirim"].tap()
        app.textFields["hisob.amount"].tap()
        app.typeText("8000000")
        app.buttons["Sana"].tap()
        app.buttons["DatePicker.NextMonth"].tap()
        app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", ", 5-")).firstMatch.tap()
        app.buttons["hisob.save"].tap()
        XCTAssertTrue(app.staticTexts["−2 000 000"].exists)
        next.tap()
        XCTAssertTrue(period.label.contains("oyligi"))
        XCTAssertTrue(app.staticTexts["+8 000 000"].exists)

        let nextSalaryMonth = period.label
        app.buttons["Davr hisoboti"].tap()
        XCTAssertTrue(reportPeriod.label.hasPrefix(nextSalaryMonth))
        app.buttons["hisob.reportDirection.income"].tap()
        app.buttons["hisob.reportChange.income.salary"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'hisob.reportEntry.' AND label CONTAINS %@", "8 000 000 so‘m")).firstMatch.exists)
    }

    func testPeriodFilterAndIndependentHistoryKinds() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launch()
        let period = app.descendants(matching: .any).matching(identifier: "hisob.month").firstMatch
        let currentMonth = period.label
        app.buttons["Oldingi oy"].tap()
        let previousMonth = period.label
        XCTAssertNotEqual(previousMonth, currentMonth)
        period.tap()
        XCTAssertFalse(app.navigationBars["Filtrlar"].exists)
        XCTAssertEqual(period.label, previousMonth)
        app.buttons["Yozuvlar tarixi"].tap()
        XCTAssertTrue(app.navigationBars["Yozuvlar tarixi"].waitForExistence(timeout: 5))
        XCTAssertFalse(period.exists)
        let filters = app.buttons["hisob.historyFilters"]
        let periodField = app.buttons["hisob.choosePeriod"]
        func openHistoryPeriod() {
            filters.tap()
            periodField.tap()
        }
        filters.tap()
        XCTAssertEqual(periodField.value as? String, currentMonth)
        periodField.tap()
        app.buttons["Barcha davrlar"].tap()
        app.buttons["hisob.direction"].tap()
        app.buttons["Chiqim"].tap()
        XCTAssertFalse(app.buttons["Kirim"].exists)
        XCTAssertEqual(app.buttons["hisob.direction"].value as? String, "Chiqim")
        app.buttons["hisob.entryType"].tap()
        app.buttons["Qarz"].tap()
        XCTAssertFalse(app.buttons["Oddiy"].exists)
        XCTAssertFalse(app.buttons["hisob.chooseFilterCategory"].exists)
        app.buttons["hisob.historyLoanState"].tap()
        app.buttons["Qisman yopilgan"].tap()
        let historyHeader = app.navigationBars["Filtrlar"]
        let applyHistory = historyHeader.buttons["Qo‘llash"]
        XCTAssertEqual(app.buttons["hisob.historyLoanState"].value as? String, "Qisman yopilgan")
        capture(app, "Hisob-tarix-filtri")
        applyHistory.tap()
        XCTAssertTrue(app.buttons["Filtrlarni tozalash: Barcha davrlar · Chiqim · Qisman yopilgan qarzlar"].exists)
        XCTAssertTrue(app.staticTexts["1 ta yozuv"].exists)
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Ali", "200 000")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["hisob.total.income"].exists)
        XCTAssertTrue(app.staticTexts["hisob.total.expense"].exists)
        filters.tap()
        historyHeader.buttons["Tozalash"].tap()
        XCTAssertTrue(historyHeader.waitForNonExistence(timeout: 3))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Filtrlarni tozalash:")).firstMatch.exists)
        openHistoryPeriod()
        XCTAssertTrue(app.buttons["Barcha davrlar"].exists)
        XCTAssertTrue(app.buttons["Sana oralig‘i"].exists)
        app.buttons["Oylik"].tap()
        app.buttons["Oldingi yil"].tap()
        let calendarMonth = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "hisob.calendarMonth.")).firstMatch
        let monthTitle = calendarMonth.label
        calendarMonth.tap()
        XCTAssertFalse(calendarMonth.exists)
        applyHistory.tap()
        XCTAssertTrue(app.buttons["Filtrlarni tozalash: " + monthTitle].exists)
        openHistoryPeriod()
        app.buttons["Sana oralig‘i"].tap()
        let start = app.buttons["Boshlanish"]
        let end = app.buttons["Tugash"]
        let days = app.collectionViews.buttons
        let first = days.matching(NSPredicate(format: "label CONTAINS %@", ", 1-")).firstMatch
        let fifteenth = days.matching(NSPredicate(format: "label CONTAINS %@", ", 15-")).firstMatch
        XCTAssertEqual(start.value as? String, "Tanlash")
        XCTAssertEqual(end.value as? String, "Tanlash")
        XCTAssertFalse(applyHistory.isEnabled)
        XCTAssertFalse(first.exists)
        capture(app, "Davr-tarix-sana-qatorlari")
        start.tap()
        first.tap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 3))
        XCTAssertEqual(end.value as? String, "Tanlash")
        XCTAssertFalse(applyHistory.isEnabled)
        end.tap()
        fifteenth.tap()
        XCTAssertTrue(fifteenth.waitForNonExistence(timeout: 3))
        XCTAssertFalse(start.exists)
        let selectedRange = app.buttons["hisob.choosePeriod"].value as? String
        XCTAssertTrue(selectedRange?.hasPrefix("1–15 ") == true)
        capture(app, "Davr-tarix-tanlangan")
        applyHistory.tap()
        XCTAssertFalse(app.buttons["Oldingi oy"].exists)
        XCTAssertTrue(app.buttons["Filtrlarni tozalash: " + (selectedRange ?? "")].exists)
        app.navigationBars["Yozuvlar tarixi"].buttons.firstMatch.tap()
        XCTAssertEqual(period.label, previousMonth)
        app.buttons["Oy hisoboti"].tap()
        XCTAssertEqual(app.staticTexts["hisob.reportPeriod"].label, previousMonth)
        XCTAssertFalse(app.buttons["Hisobot filtrlari"].exists)
        app.navigationBars["Oy hisoboti"].buttons.firstMatch.tap()
        XCTAssertEqual(period.label, previousMonth)
        app.buttons["Yozuvlar tarixi"].tap()
        filters.tap()
        XCTAssertEqual(periodField.value as? String, currentMonth)
        XCTAssertEqual(app.buttons["hisob.direction"].value as? String, "Barchasi")
        capture(app, "Hisob-Sana")
    }

    func testCreateEditUndoHistoryAndReport() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewOpenLoans"]
        app.launch()
        app.buttons["Hisob sozlamalari"].tap()
        XCTAssertFalse(app.segmentedControls["hisob.defaultUnit"].exists)
        app.buttons["Yopish"].tap()
        let add = app.buttons["hisob.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let amount = app.textFields["hisob.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertFalse(app.segmentedControls["hisob.unit"].exists)
        amount.tap(); amount.typeText("24000000")
        XCTAssertEqual(amount.value as? String, "24 000 000")
        amount.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        amount.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "45000")
        XCTAssertEqual(amount.value as? String, "45 000")
        let note = app.textFields["Izoh"].exists ? app.textFields["Izoh"] : app.textViews["Izoh"]
        note.tap(); note.typeText("Tushlik — UI sinov")
        XCTAssertFalse(app.buttons["Tayyor"].exists)
        capture(app, "Hisob-entry")
        if app.keyboards.firstMatch.exists { app.scrollViews["hisob.entryScroll"].swipeUp() }
        app.buttons["hisob.save"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Tushlik — UI sinov")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture(app, "Hisob-main")
        row.tap()
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        amount.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "50000")
        XCTAssertFalse(app.buttons["Tayyor"].exists)
        if app.keyboards.firstMatch.exists { app.scrollViews["hisob.entryScroll"].swipeUp() }
        app.buttons["hisob.save"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("50 000"), "Edited amount must be visible in the journal")
        row.tap()
        app.buttons["Yozuvni o‘chirish"].tap()
        app.buttons["O‘chirish"].tap()
        let undo = app.buttons["Tiklash"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3)); undo.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.buttons["Yozuvlar tarixi"].tap()
        XCTAssertTrue(app.navigationBars["Yozuvlar tarixi"].waitForExistence(timeout: 5))
        let search = app.textFields["hisob.searchField"]
        capture(app, "Hisob-history-before-search")
        XCTAssertFalse(search.exists)
        app.buttons["hisob.search"].tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("UI sinov")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture(app, "Hisob-history")
        app.buttons["Bekor qilish"].tap()
        app.navigationBars.buttons["BackButton"].tap()
        XCTAssertTrue(app.buttons["Oy hisoboti"].waitForExistence(timeout: 5))
        app.buttons["Oy hisoboti"].tap()
        XCTAssertTrue(app.navigationBars["Oy hisoboti"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Xarajatlar tarkibi"].exists)
        XCTAssertTrue(app.buttons["hisob.reportCategory.expense.food"].waitForExistence(timeout: 5))
        capture(app, "Hisob-report")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        row.tap()
        app.buttons["Yozuvni o‘chirish"].tap(); app.buttons["O‘chirish"].tap()
        app.buttons["Hisob sozlamalari"].tap()
        XCTAssertFalse(app.segmentedControls["hisob.defaultUnit"].exists)
        capture(app, "Hisob-unit-settings")
        app.buttons["Yopish"].tap()
        add.tap()
        XCTAssertFalse(app.segmentedControls["hisob.unit"].exists)
        amount.tap(); amount.typeText("25000")
        XCTAssertEqual(amount.value as? String, "25 000")
        note.tap(); note.typeText("Tushlik — UI birlik sinov")
        capture(app, "Hisob-number-entry")
        if app.keyboards.firstMatch.exists { app.scrollViews["hisob.entryScroll"].swipeUp() }
        app.buttons["hisob.save"].tap()
        let scaledRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Tushlik — UI birlik sinov")).firstMatch
        XCTAssertTrue(scaledRow.waitForExistence(timeout: 5))
        XCTAssertTrue(scaledRow.label.contains("25 000"))
        capture(app, "Hisob-number-main")
        // Bring the entire row above the bottom inset before reopening it.
        app.scrollViews.firstMatch.swipeUp()
        scaledRow.tap()
        XCTAssertTrue(amount.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.segmentedControls["hisob.unit"].exists)
        XCTAssertEqual(amount.value as? String, "25 000")
        app.buttons["Yozuvni o‘chirish"].tap(); app.buttons["O‘chirish"].tap()
        app.buttons["Hisob sozlamalari"].tap()
        XCTAssertFalse(app.segmentedControls["hisob.defaultUnit"].exists)
        app.buttons["Yopish"].tap()
        let undoGone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["Tiklash"])
        XCTAssertEqual(XCTWaiter.wait(for: [undoGone], timeout: 12), .completed)
        XCTAssertTrue(app.staticTexts["hisob.available"].exists)
        add.tap()
        XCTAssertFalse(app.segmentedControls["hisob.unit"].exists)
        app.buttons["Yopish"].tap()
        capture(app, "Hisob-summary-exact-final")
    }
    func testDefaultCategoryAndArchivePreserveHistory() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Hisob"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Hisob"].tap()
        let categoryName = "UI " + String(UUID().uuidString.prefix(8))
        let noteText = "Arxiv sinovi " + categoryName
        app.buttons["Hisob sozlamalari"].tap()
        app.buttons["Kategoriya qo‘shish"].tap()
        let name = app.textFields["Kategoriya nomi"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText(categoryName)
        app.buttons["Saqlash"].tap()
        let category = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "hisob.category.", categoryName)).firstMatch
        for _ in 0..<5 where !category.isHittable { app.swipeUp() }
        XCTAssertTrue(category.isHittable)
        category.tap(); app.buttons["Asosiy qilish"].tap()
        XCTAssertTrue(category.label.contains("Asosiy"))
        capture(app, "Hisob-default-category")
        app.buttons["Yopish"].tap()
        app.terminate(); app.launch()
        app.tabBars.buttons["Hisob"].tap()
        app.buttons["hisob.add"].tap()
        let picker = app.buttons["hisob.categoryPicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue(picker.label.contains(categoryName), picker.debugDescription)
        let amount = app.textFields["hisob.amount"]
        amount.tap(); amount.typeText("12500")
        let note = app.textFields["Izoh"].exists ? app.textFields["Izoh"] : app.textViews["Izoh"]
        note.tap(); note.typeText(noteText)
        if app.keyboards.firstMatch.exists { app.scrollViews["hisob.entryScroll"].swipeUp() }
        app.buttons["hisob.save"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", noteText)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.buttons["Hisob sozlamalari"].tap()
        for _ in 0..<5 where !category.isHittable { app.swipeUp() }
        category.tap(); app.buttons["Arxivlash"].tap()
        capture(app, "Hisob-archive-confirmation")
        app.buttons["Arxivlash"].tap()
        XCTAssertFalse(category.exists)
        app.buttons["Yopish"].tap()
        XCTAssertTrue(row.label.contains(categoryName) && row.label.contains("Arxivlangan"))
        capture(app, "Hisob-archived-history")
        row.tap()
        XCTAssertTrue(picker.label.contains(categoryName))
        app.buttons["hisob.save"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Editing can retain archived category")
        app.buttons["hisob.add"].tap()
        XCTAssertTrue(picker.label.contains("Boshqa"), "Deleted default must fall back")
        picker.tap()
        XCTAssertFalse(app.buttons[categoryName + " · Arxivlangan"].exists, "Archive absent from new entry picker")
        app.buttons["Boshqa"].firstMatch.tap()
        app.buttons["Yopish"].tap()
        row.tap(); app.buttons["Yozuvni o‘chirish"].tap(); app.buttons["O‘chirish"].tap()
        app.buttons["Hisob sozlamalari"].tap()
        let food = app.buttons["hisob.category.expense.food"]
        for _ in 0..<5 where !food.isHittable { app.swipeUp() }
        food.tap(); app.buttons["Asosiy qilish"].tap()
        app.buttons["Yopish"].tap()
    }

    func testDeletingSelectedCategoryInsideDraftUsesFallback() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Hisob"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Hisob"].tap()
        app.buttons["hisob.add"].tap()
        let picker = app.buttons["hisob.categoryPicker"]
        let initialSelection = picker.label
        let addCategory = app.buttons["Kategoriya qo‘shish"]
        XCTAssertFalse(addCategory.exists)
        picker.tap()
        for _ in 0..<6 where !addCategory.isHittable { app.swipeUp() }
        addCategory.tap()
        let name = "Draft " + String(UUID().uuidString.prefix(8))
        let field = app.textFields["Kategoriya nomi"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText(name)
        app.buttons["Saqlash"].tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue(picker.label.contains(name))
        picker.tap()
        for _ in 0..<6 where !addCategory.isHittable { app.swipeUp() }
        addCategory.tap()
        let category = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "hisob.category.", name)).firstMatch
        for _ in 0..<6 where !category.isHittable { app.swipeUp() }
        category.tap(); app.buttons["O‘chirish"].tap(); app.buttons["O‘chirish"].tap()
        app.navigationBars["Yangi kategoriya"].buttons["Yopish"].tap()
        XCTAssertTrue(addCategory.waitForExistence(timeout: 5))
        app.navigationBars["Kategoriya"].buttons.element(boundBy: 0).tap()
        XCTAssertFalse(picker.label.contains(name), "Removed category cannot remain selected beneath a sheet")
        XCTAssertEqual(picker.label, initialSelection)
        app.buttons["Yopish"].tap()
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

final class MenuUITests: XCTestCase {
    func testRegionSearchIncludesDistrictsAndProvinceNames() {
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Namoz"].tap()
        app.buttons["namoz.region"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("chilonzor")
        XCTAssertTrue(app.buttons["Chilonzor"].waitForExistence(timeout: 3))
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 9) + "Toshkent shahri")
        XCTAssertTrue(app.buttons["Bektemir"].waitForExistence(timeout: 3))
        search.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        XCTAssertEqual(search.value as? String, "Toshkent shahri")
        XCTAssertTrue(app.buttons["Bektemir"].isHittable)
    }

    func testCompactPrayerOptions() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Namoz"].tap()
        for name in ["Quyosh", "Peshin", "Asr", "Shom", "Xufton", "Bomdod"] {
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 8), name)
            row.tap()
            XCTAssertTrue(app.navigationBars[name + " sozlamalari"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts[name + " vaqti"].exists)
            let reminder = app.descendants(matching: .any)["prayer.reminder"].firstMatch
            let signal = app.descendants(matching: .any)["prayer.signal"].firstMatch
            XCTAssertTrue(reminder.isHittable && signal.isHittable)
            XCTAssertFalse(app.buttons["1 daqiqadan keyin signalni sinash"].exists)
            if name == "Bomdod" {
                capture(app, "Bomdod-sozlamalari")
                let time = app.staticTexts["prayer.adjustedTime"]
                let originalTime = time.label
                reminder.tap()
                for option in ["O‘chiq", "5 daqiqa oldin", "10 daqiqa oldin", "15 daqiqa oldin", "30 daqiqa oldin"] {
                    XCTAssertTrue(app.buttons[option].firstMatch.exists)
                }
                app.buttons["10 daqiqa oldin"].tap()
                let stepper = app.steppers.firstMatch
                let increment = stepper.buttons.element(boundBy: 1)
                (increment.isEnabled ? increment : stepper.buttons.element(boundBy: 0)).tap()
                XCTAssertNotEqual(time.label, originalTime)
                let parts = time.label.split(separator: ":").compactMap { Int($0) }
                XCTAssertEqual(parts.count, 2)
                let minutes = (parts[0] * 60 + parts[1] + 1440 - 10) % 1440
                let expected = String(format: "Eslatma %02d:%02d da keladi.", minutes / 60, minutes % 60)
                XCTAssertTrue(app.staticTexts[expected].exists)
                signal.tap()
                app.buttons["Qisqa ovoz"].tap()
                XCTAssertTrue(app.buttons["Ovozni tinglash"].isHittable)
                capture(app, "Bomdod-eslatma")
            }
            app.buttons["Yopish"].tap()
        }
    }

    func testModuleSettingsSaveInNavigationBar() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        func assertHeader(_ bar: XCUIElement, title: String, save: XCUIElement) {
            let name = bar.staticTexts[title].firstMatch
            let close = bar.buttons["Yopish"]
            XCTAssertTrue(name.waitForExistence(timeout: 5), title)
            XCTAssertTrue(close.isHittable, title)
            XCTAssertEqual(name.frame.midX, bar.frame.midX, accuracy: 3, bar.debugDescription)
            XCTAssertLessThanOrEqual(close.frame.maxX, name.frame.minX + 1, title)
            XCTAssertLessThanOrEqual(name.frame.maxX, save.frame.minX + 1, title)
        }
        app.buttons["app.settings"].tap()
        let global = app.navigationBars["Sozlamalar"]
        assertHeader(global, title: "Sozlamalar", save: global.buttons["menus.save"])
        capture(app, "Sozlamalar-forma")
        global.buttons["Yopish"].tap()
        for section in ["Hisob", "Eslatmalar", "Nasihat"] {
            app.tabBars.buttons[section].tap()
            app.navigationBars.buttons[section + " sozlamalari"].tap()
            let bar = app.navigationBars.firstMatch
            let save = section == "Eslatmalar" ? bar.buttons["reminders.settings.save"] : bar.buttons["Saqlash"]
            XCTAssertTrue(save.waitForExistence(timeout: 5), section)
            XCTAssertTrue(save.isHittable)
            XCTAssertGreaterThan(save.frame.midX, bar.frame.midX)
            assertHeader(bar, title: section == "Eslatmalar" ? "Eslatma sozlamalari" : section + " sozlamalari", save: save)
            if section == "Eslatmalar" {
                let toggle = app.switches["reminders.notifications"]
                let sound = app.switches["reminders.sound"]
                XCTAssertEqual(toggle.label, "Bildirishnomalar")
                XCTAssertEqual(sound.label, "Bildirishnoma ovozi")
                XCTAssertFalse(app.staticTexts["Ruxsat"].exists)
                XCTAssertFalse(app.staticTexts["Oxirgi xabar"].exists)
                let systemSettings = app.buttons["iPhone sozlamalarini ochish"]
                capture(app, section + "-sozlamalari")
                if toggle.value as? String == "1" {
                    XCTAssertEqual(systemSettings.exists, app.staticTexts["Bildirishnomalarga ruxsat berilmagan."].exists)
                    let control = toggle.switches.firstMatch
                    (control.exists ? control : toggle).tap()
                }
                XCTAssertEqual(toggle.value as? String, "0")
                let soundControl = sound.switches.firstMatch
                XCTAssertFalse((soundControl.exists ? soundControl : sound).isEnabled)
                capture(app, "Eslatmalar-ochiq-emas")
                XCTAssertFalse(systemSettings.exists)
                XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Navbatda:'")).firstMatch.exists)
                XCTAssertFalse(app.staticTexts["Shu telefonda saqlanadi"].exists)
            } else { capture(app, section + "-sozlamalari") }
            switch section {
            case "Hisob": save.tap()
            case "Eslatmalar": bar.buttons["reminders.settings.close"].tap()
            default: bar.buttons["Yopish"].tap()
            }
        }
    }

    func testAdviceSettingsScheduleAndNotifications() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-app.appearance", "dark"]
        app.launch()
        app.tabBars.buttons["Nasihat"].tap()
        let settings = app.navigationBars.buttons["Nasihat sozlamalari"]
        settings.tap()
        let bar = app.navigationBars["Nasihat sozlamalari"]
        let interval = app.buttons["nasihat.interval"]
        let alerts = app.switches["Bildirishnoma yuborish"]
        let sound = app.switches["Ovoz"]
        XCTAssertTrue(interval.waitForExistence(timeout: 8))
        XCTAssertLessThan(interval.frame.maxY, alerts.frame.minY)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["nasihat.schedule.start"].firstMatch.isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["nasihat.schedule.end"].firstMatch.isHittable)
        let originalInterval = interval.value as? String

        let alertSwitch = alerts.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        let wasEnabled = alerts.value as? String == "1"
        if !wasEnabled { alertSwitch.tap() }
        XCTAssertTrue(sound.exists)
        let soundValue = sound.value as? String
        capture(app, "Nasihat-jadval")
        alertSwitch.tap()
        XCTAssertFalse(sound.exists)
        XCTAssertTrue(app.staticTexts["Nasihatlar ilovada jadval bo‘yicha keladi."].exists)
        XCTAssertTrue(interval.isEnabled)
        capture(app, "Nasihat-xabarsiz")
        alertSwitch.tap()
        XCTAssertEqual(sound.value as? String, soundValue)

        interval.tap()
        app.buttons["Har 6 soatda"].tap()
        bar.buttons["Yopish"].tap()
        settings.tap()
        XCTAssertEqual(interval.value as? String, originalInterval)
        XCTAssertEqual(alerts.value as? String == "1", wasEnabled)
        bar.buttons["Saqlash"].tap()
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        XCTAssertTrue(app.tabBars.buttons["Nasihat"].isHittable)
    }

    func testMainToolbarsPlaceGlobalActionsBeforeSectionSettings() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-qori.readingLayout", "Oyatma-oyat", "-qori.showTranslation", "YES"]
        app.launch()
        let primary = try XCTUnwrap(app.tabBars.buttons.allElementsBoundByIndex.first(where: \.isSelected)?.label)
        for section in ["Namoz", "Qori", "Nasihat", "Hisob", "Eslatmalar"] {
            app.tabBars.buttons[section].tap()
            let buttons = app.navigationBars.buttons
            let gear = buttons["app.settings"]
            let title = app.navigationBars.staticTexts[section].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 5), section)
            let labelWidth = (section as NSString).size(withAttributes: [.font: UIFont.preferredFont(forTextStyle: .title1)]).width
            XCTAssertGreaterThanOrEqual(title.frame.width + 2, labelWidth, section)
            XCTAssertLessThan(title.frame.midX, app.frame.midX, section)
            XCTAssertEqual(gear.exists, section == primary, section)
            if section == primary { XCTAssertLessThanOrEqual(gear.frame.maxX, title.frame.minX + 1) }
            XCTAssertFalse(buttons["toolbar.widgets"].exists)
            let settings = buttons[section + " sozlamalari"]
            if section == "Namoz" {
                XCTAssertFalse(settings.exists)
            } else {
                XCTAssertTrue(settings.isHittable, section)
                XCTAssertLessThan(title.frame.midX, settings.frame.midX)
            }
            capture(app, section + "-toolbar")
            if section == "Nasihat" {
                let sources = buttons["Manbalarni tanlash"]
                let saved = buttons["Saqlangan nasihatlar"]
                XCTAssertLessThan(title.frame.midX, sources.frame.midX)
                XCTAssertLessThan(sources.frame.midX, saved.frame.midX)
                XCTAssertLessThan(saved.frame.midX, settings.frame.midX)
                saved.tap()
                XCTAssertTrue(app.navigationBars["Saqlanganlar"].waitForExistence(timeout: 5))
                app.navigationBars.buttons["BackButton"].tap()
                sources.tap()
                XCTAssertTrue(app.navigationBars["Manbalar"].waitForExistence(timeout: 5))
                app.navigationBars.buttons["BackButton"].tap()
            } else if section == "Hisob" {
                let report = buttons["Oy hisoboti"]
                report.tap()
                XCTAssertTrue(app.navigationBars["Oy hisoboti"].waitForExistence(timeout: 5))
                app.navigationBars.buttons["BackButton"].tap()
            } else if section == "Qori" {
                settings.tap()
                XCTAssertTrue(app.staticTexts["Fotiha · 1-oyat"].waitForExistence(timeout: 8))
                let page = app.scrollViews["qori.settings.page"]
                let translation = page.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Меҳрибон")).firstMatch
                XCTAssertTrue(translation.exists)
                let controls = app.staticTexts["O‘qish foni"]
                XCTAssertLessThanOrEqual(translation.frame.maxY, controls.frame.minY)
                XCTAssertLessThan(controls.frame.minY - translation.frame.maxY, 60)
                let bar = app.navigationBars["O‘qish sozlamalari"]
                XCTAssertLessThan(abs(bar.staticTexts["O‘qish sozlamalari"].frame.midY - bar.buttons["Yopish"].frame.midY), 8)
                capture(app, "Qori-namuna")
                let before = controls.frame.minY
                let sampleBefore = translation.frame.minY
                page.swipeUp()
                let distance = before - controls.frame.minY
                XCTAssertGreaterThan(distance, 10)
                XCTAssertEqual(sampleBefore - translation.frame.minY, distance, accuracy: 2)
                app.buttons["Yopish"].tap()
            }
            guard section == primary else { continue }
            gear.tap()
            XCTAssertTrue(app.navigationBars["Sozlamalar"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["app.widgets"].exists)
            XCTAssertFalse(app.buttons["Namoz sozlamalari"].exists)
            app.buttons["Yopish"].tap()
        }
    }

    func testSavedAdviceListOpensFullAdvice() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Nasihat"].tap()
        app.navigationBars.buttons["Saqlangan nasihatlar"].tap()
        XCTAssertTrue(app.buttons["nasihat.sourceFilter"].waitForExistence(timeout: 4))
        let share = app.buttons["Ulashish"].firstMatch
        let remove = app.buttons["Saqlanganlardan olib tashlash"]
        XCTAssertFalse(remove.exists)
        XCTAssertFalse(share.exists)
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'nasihat.saved.item.'")).firstMatch
        guard entry.exists else {
            XCTAssertTrue(app.staticTexts["Saqlangan nasihatlar yo‘q"].exists)
            throw XCTSkip("Saqlangan nasihat bo‘lganda to‘liq matn tekshiriladi.")
        }
        capture(app, "Nasihat-Saqlangan-royxat")
        entry.tap()
        for _ in 0..<12 where !share.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(share.isHittable)
        XCTAssertTrue(remove.isHittable)
        capture(app, "Nasihat-Saqlangan-ichida")
    }

    func testRemoveNewBookmarkFromSavedDetail() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Nasihat"].tap()
        let saved = app.navigationBars.buttons["Saqlangan nasihatlar"]
        let back = app.navigationBars.buttons["BackButton"]
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'nasihat.saved.item.'"))
        saved.tap()
        let previous = Set(rows.allElementsBoundByIndex.map(\.identifier))
        back.tap()

        let history = app.buttons["nasihat.history"]
        for _ in 0..<12 where !history.isHittable { app.scrollViews.firstMatch.swipeUp() }
        history.tap()
        let entries = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'nasihat.history.item.'"))
        var added = false
        for entry in entries.allElementsBoundByIndex {
            entry.tap()
            let save = app.buttons["Saqlash"]
            if save.exists {
                for _ in 0..<12 where !save.isHittable { app.scrollViews.firstMatch.swipeUp() }
                save.tap()
                added = true
            }
            back.tap()
            if added { break }
        }
        guard added else { throw XCTSkip("Sinov uchun saqlanmagan nasihat kerak.") }
        back.tap()
        saved.tap()
        let newRow = try XCTUnwrap(rows.allElementsBoundByIndex.first { !previous.contains($0.identifier) })
        let identifier = newRow.identifier
        newRow.tap()
        let remove = app.buttons["Saqlanganlardan olib tashlash"]
        for _ in 0..<12 where !remove.isHittable { app.scrollViews.firstMatch.swipeUp() }
        remove.tap()
        if !app.navigationBars["Saqlanganlar"].exists { back.tap() }
        XCTAssertTrue(app.navigationBars["Saqlanganlar"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[identifier].exists)
        XCTAssertEqual(Set(rows.allElementsBoundByIndex.map(\.identifier)), previous)
    }

    func testNasihatHistoryAndShareWithExistingDeliveries() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Nasihat"].tap()
        let scroll = app.scrollViews.firstMatch
        let read = app.buttons["O‘qidim"]
        let share = app.buttons["Ulashish"].firstMatch
        let history = app.buttons["nasihat.history"]
        XCTAssertTrue(history.waitForExistence(timeout: 8))
        if read.exists {
            for _ in 0..<16 where !read.isHittable { scroll.swipeUp() }
            XCTAssertTrue(share.isHittable)
            let save = app.buttons.matching(NSPredicate(format: "label IN %@", ["Saqlash", "Saqlangan"])).firstMatch
            XCTAssertLessThan(save.frame.midX, share.frame.midX)
            XCTAssertLessThan(share.frame.maxY, read.frame.midY)
            capture(app, "Nasihat-Yangi")
            for _ in 0..<16 where !history.isHittable { scroll.swipeDown() }
        }
        history.tap()
        let filter = app.buttons["nasihat.sourceFilter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 4))
        XCTAssertEqual(filter.value as? String, "Barcha manbalar")
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'nasihat.history.item.'")).firstMatch
        guard entry.waitForExistence(timeout: 3) else {
            XCTAssertTrue(app.staticTexts["Hozircha o‘qilgan nasihatlar yo‘q"].exists)
            throw XCTSkip("O‘qilgan nasihat bo‘lganda manba va ulashish tekshiriladi.")
        }
        filter.tap()
        let source = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'nasihat.filter.book.'")).firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 4))
        let title = source.label
        source.tap()
        XCTAssertEqual(filter.value as? String, title)
        XCTAssertTrue(entry.exists)
        filter.tap()
        app.buttons["Barcha manbalar"].tap()
        XCTAssertEqual(filter.value as? String, "Barcha manbalar")
        XCTAssertFalse(app.navigationBars.buttons["app.settings"].exists)
        XCTAssertFalse(app.navigationBars.buttons["Nasihat sozlamalari"].exists)
        XCTAssertFalse(share.exists)
        capture(app, "Nasihat-Manba-tarixi")
        entry.tap()
        for _ in 0..<12 where !share.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertFalse(read.exists)
        XCTAssertTrue(share.isHittable)
        XCTAssertFalse(app.navigationBars.buttons["app.settings"].exists)
        XCTAssertFalse(app.navigationBars.buttons["Nasihat sozlamalari"].exists)
        capture(app, "Nasihat-Oqilgan")
        share.tap()
        let activity = app.otherElements["ActivityListView"]
        XCTAssertTrue(activity.waitForExistence(timeout: 8), app.debugDescription)
        capture(app, "Nasihat-Ulashish")
    }

    func testMenuColumnHeadersAndAppearanceOrder() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        openMenus(app)
        let appearance = app.segmentedControls["settings.appearance"]
        let name = app.staticTexts["Menyu"]
        let primary = app.staticTexts["Asosiy"]
        let enabled = app.staticTexts["Yoqish"]
        let star = app.buttons["menus.primary.option.namoz"]
        let toggle = app.switches["menus.toggle.namoz"].firstMatch
        XCTAssertLessThan(appearance.frame.maxY, app.staticTexts["Mening menyularim"].frame.minY)
        XCTAssertLessThan(name.frame.midX, primary.frame.midX)
        XCTAssertLessThan(primary.frame.maxY, star.frame.minY)
        XCTAssertEqual(primary.frame.midX, star.frame.midX, accuracy: 4)
        XCTAssertEqual(enabled.frame.midX, toggle.frame.midX, accuracy: 4)
        capture(app, "Sozlamalar-ustunlar")
    }

    func testPersonalMenusSaveCancelDefaultAndSingleModule() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        openMenus(app)
        capture(app, "Sozlamalar-asosiy")
        for name in ["namoz", "qori", "nasihat", "hisob", "eslatmalar"] { setToggle(app, name, on: true) }
        let primary = app.buttons["menus.primary.option.hisob"]
        XCTAssertTrue(primary.isHittable)
        primary.tap()
        XCTAssertTrue(primary.isSelected)
        XCTAssertFalse(app.buttons["menus.primary.option.namoz"].isSelected)
        capture(app, "Mening-menyularim-all")
        for name in ["namoz", "qori", "nasihat", "eslatmalar"] { setToggle(app, name, on: false) }
        XCTAssertFalse(app.switches["menus.toggle.hisob"].isEnabled)
        XCTAssertFalse(app.buttons["menus.primary.option.qori"].isEnabled)
        capture(app, "Mening-menyularim-single")
        app.buttons["menus.save"].tap()
        XCTAssertTrue(app.buttons["hisob.add"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertTrue(app.buttons["app.settings"].exists)
        capture(app, "Hisob-single-menu")
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["hisob.add"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        openMenus(app)
        setToggle(app, "namoz", on: true)
        app.buttons["Yopish"].tap()
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        openMenus(app)
        for name in ["namoz", "qori", "nasihat", "eslatmalar"] { setToggle(app, name, on: true) }
        app.buttons["menus.save"].tap()
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["hisob.add"].waitForExistence(timeout: 10), "Chosen primary must open even with all tabs")
        XCTAssertTrue(app.tabBars.buttons["Namoz"].exists)
        for name in ["Namoz", "Qori", "Nasihat", "Hisob", "Eslatmalar"] {
            app.tabBars.buttons[name].tap()
            XCTAssertEqual(app.buttons["app.settings"].exists, name == "Hisob")
        }
        app.tabBars.buttons["Hisob"].tap()
        openMenus(app)
        app.buttons["menus.primary.option.namoz"].tap()
        app.buttons["menus.save"].tap()
    }
    func testReorderMenusPersists() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        openMenus(app)
        for name in ["namoz", "qori", "nasihat", "hisob", "eslatmalar"] { setToggle(app, name, on: true) }
        let first = app.cells.containing(.switch, identifier: "menus.toggle.namoz").firstMatch
        let last = app.cells.containing(.switch, identifier: "menus.toggle.hisob").firstMatch
        let handle = last.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "Hisob")).firstMatch
        XCTAssertTrue(handle.isHittable)
        handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 1, thenDragTo: first.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.1)),
                   withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertEqual(app.switches.element(boundBy: 0).identifier, "menus.toggle.hisob")
        capture(app, "Menus-reordered")
        app.buttons["menus.save"].tap()
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["Hisob"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.tabBars.buttons.element(boundBy: 0).label, "Hisob")
        openMenus(app)
        let nowFirst = app.cells.containing(.switch, identifier: "menus.toggle.hisob").firstMatch
        let nowLast = app.cells.containing(.switch, identifier: "menus.toggle.nasihat").firstMatch
        let restoredHandle = nowFirst.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "Hisob")).firstMatch
        XCTAssertTrue(restoredHandle.isHittable)
        restoredHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 1, thenDragTo: nowLast.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.9)),
                   withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertEqual(app.switches.element(boundBy: 0).identifier, "menus.toggle.namoz")
        capture(app, "Mening-menyularim-all")
        app.buttons["menus.save"].tap()
        XCTAssertEqual(app.tabBars.buttons.element(boundBy: 0).label, "Namoz")
    }
    func testWidgetKeepsPrayerAndHidesDisabledModule() {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launch()
        openMenus(app)
        for name in ["namoz", "qori", "nasihat", "hisob", "eslatmalar"] { setToggle(app, name, on: true) }
        app.buttons["menus.save"].tap()
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(home.staticTexts["Namoz"].firstMatch.waitForExistence(timeout: 30), home.debugDescription)
        XCTAssertFalse(home.buttons["Keyingi bo‘lim"].exists)
        capture(home, "Widget-home-prayer")
        let countdown = home.staticTexts["widget.countdown"].firstMatch
        // A freshly cloned simulator starts on page one, with the small widget.
        for _ in 0..<3 where !countdown.exists { home.swipeLeft() }
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        let durationPattern = #"^Qoldi: (?:\d+ soat(?: \d+ daqiqa)?|\d+ daqiqa)$"#
        let initial = countdown.label
        XCTAssertTrue(initial.range(of: durationPattern, options: .regularExpression) != nil, initial)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", initial), object: countdown)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 75), .completed, "Home countdown must change without opening the app")
        let updated = countdown.label
        XCTAssertTrue(updated.range(of: durationPattern, options: .regularExpression) != nil, updated)
        XCTAssertNotEqual(updated, initial)
        // AX text can update before SpringBoard commits its next rendered frame.
        // Keep the evidence screenshot after that frame has had time to draw.
        Thread.sleep(forTimeInterval: 2)
        capture(home, "Widget-home-minute-changed")
        app.activate(); openMenus(app)
        setToggle(app, "namoz", on: false)
        app.buttons["menus.save"].tap()
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(home.staticTexts["Bo‘lim o‘chirilgan"].firstMatch.waitForExistence(timeout: 30))
        capture(home, "Widget-home-disabled")
        app.activate(); openMenus(app)
        setToggle(app, "namoz", on: true)
        app.buttons["menus.save"].tap()
    }
    private func openMenus(_ app: XCUIApplication) {
        let gear = app.buttons["app.settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10)); gear.tap()
        XCTAssertTrue(app.switches["menus.toggle.namoz"].waitForExistence(timeout: 4))
        let content = app.scrollViews["settings.content"]
        XCTAssertTrue(content.exists)
        for section in ["Qori", "Nasihat", "Hisob", "Eslatmalar"] {
            XCTAssertFalse(content.buttons[section + " sozlamalari"].exists)
        }
        XCTAssertTrue(app.buttons["menus.save"].waitForExistence(timeout: 4))
    }
    private func setToggle(_ app: XCUIApplication, _ name: String, on: Bool) {
        let item = app.switches["menus.toggle." + name]
        XCTAssertTrue(item.waitForExistence(timeout: 3), app.debugDescription)
        if (item.value as? String == "1") != on {
            // SwiftUI exposes both the full row and its native UISwitch. Tap
            // the actual control so edit-mode row/reorder geometry cannot steal it.
            let control = item.switches.firstMatch
            (control.exists ? control : item).tap()
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", on ? "1" : "0"), object: item)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 4), .completed)
        }
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}

final class WidgetUITests: XCTestCase {
    func testAllApprovedGallerySizes() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launch()
        let settings = app.buttons["app.settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 15)); settings.tap()
        app.buttons["app.widgets"].tap()
        let examples = app.switches["widgets.examples"]
        XCTAssertTrue(examples.waitForExistence(timeout: 5))
        let control = examples.switches.firstMatch
        (control.exists ? control : examples).tap()
        XCTAssertEqual(examples.value as? String, "1")
        XCTAssertFalse(app.buttons["widgets.module.qori"].exists)
        for module in ["namoz", "hisob", "eslatmalar", "nasihat"] {
            app.buttons["widgets.module." + module].tap()
            for size in ["small", "medium", "large"] {
                app.buttons["widgets.size." + size].tap()
                if module == "namoz" {
                    let preview = app.otherElements["widget.namoz." + size]
                    XCTAssertTrue(preview.waitForExistence(timeout: 5))
                    let countdown = preview.staticTexts["widget.countdown"].firstMatch
                    XCTAssertEqual(countdown.exists, size != "small")
                    XCTAssertFalse(preview.staticTexts["Bugungi jadval"].exists)
                    XCTAssertEqual(preview.staticTexts["Asr"].exists, size == "large")
                    if size != "small" {
                        XCTAssertEqual(countdown.label, "Qoldi: 4 soat 3 daqiqa")
                        let prayerTime = preview.staticTexts["12:07"].firstMatch
                        XCTAssertEqual(countdown.frame.midX, prayerTime.frame.midX, accuracy: 1)
                    }
                }
                if module == "eslatmalar" {
                    XCTAssertEqual(app.staticTexts["10 sahifa mutolaa qiling."].exists, size != "small")
                    XCTAssertFalse(app.buttons["Bajarildi"].exists)
                    if size == "large" { XCTAssertTrue(app.staticTexts["Onamga qo‘ng‘iroq"].exists) }
                }
                if module == "nasihat" && size == "small" { XCTAssertTrue(app.staticTexts["2 ta o‘qilmagan nasihat"].exists) }
                if module == "hisob" {
                    let preview = app.otherElements["widget.hisob." + size]
                    XCTAssertTrue(preview.exists)
                    XCTAssertFalse(preview.staticTexts["Balans"].exists)
                    XCTAssertFalse(preview.staticTexts["Umumiy qoldiq"].exists)
                }
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "Widget-\(module)-\(size)"; shot.lifetime = .keepAlways; add(shot)
            }
        }
    }
    @available(iOS 16.4, *)
    func testWidgetAddEntryColdAndWarmLinks() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let url = URL(string: "qori-namoz://hisob/add")!
        app.terminate(); app.open(url)
        XCTAssertTrue(app.textFields["hisob.amount"].waitForExistence(timeout: 15), "Cold widget tap opens a new entry")
        app.buttons["Yopish"].tap()
        app.open(url)
        XCTAssertTrue(app.textFields["hisob.amount"].waitForExistence(timeout: 10), "Repeated widget tap opens a fresh entry")
        app.buttons["Yopish"].tap()
    }
}

final class AppearanceUITests: XCTestCase {
    func testAppearanceSelectionPersistsAcrossRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let primaryTab = app.tabBars.buttons.allElementsBoundByIndex.first(where: \.isSelected)?.label
        let settings = app.buttons["app.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        settings.tap()
        let picker = app.segmentedControls["settings.appearance"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let original = ["Tizim", "Yorug‘", "Qorong‘i"].first { picker.buttons[$0].isSelected } ?? "Tizim"
        defer {
            if !picker.exists {
                if let primaryTab { app.tabBars.buttons[primaryTab].tap() }
                settings.tap()
            }
            picker.buttons[original].tap()
            app.buttons["Yopish"].tap()
        }
        picker.buttons["Qorong‘i"].tap()
        XCTAssertTrue(picker.buttons["Qorong‘i"].isSelected)
        assertAppearance(app, dark: true)
        capture(app, "Appearance-dark-settings")
        app.buttons["Yopish"].tap()
        for title in ["Namoz", "Qori", "Nasihat", "Hisob", "Eslatmalar"] {
            let tab = app.tabBars.buttons[title]
            if tab.exists { tab.tap(); capture(app, "Appearance-dark-" + title) }
        }
        app.terminate()
        app.launch()
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        settings.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue(picker.buttons["Qorong‘i"].isSelected, "Appearance must persist after relaunch")
        picker.buttons["Yorug‘"].tap()
        XCTAssertTrue(picker.buttons["Yorug‘"].isSelected)
        assertAppearance(app, dark: false)
        capture(app, "Appearance-light-settings")
        app.buttons["Yopish"].tap()
        for title in ["Namoz", "Qori", "Nasihat", "Hisob", "Eslatmalar"] {
            let tab = app.tabBars.buttons[title]
            if tab.exists { tab.tap(); capture(app, "Appearance-light-" + title) }
        }
        if let primaryTab { app.tabBars.buttons[primaryTab].tap() }
        settings.tap()
        picker.buttons["Tizim"].tap()
        XCTAssertTrue(picker.buttons["Tizim"].isSelected)
    }

    private func assertAppearance(_ app: XCUIApplication, dark: Bool) {
        // Average rendered pixels verifies that the sheet actually changes,
        // independently of the selected label or stored preference.
        let screenshot = CIImage(cgImage: app.screenshot().image.cgImage!)
        let average = screenshot.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: screenshot.extent)])
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext().render(average, toBitmap: &pixel, rowBytes: 4,
                           bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8,
                           colorSpace: CGColorSpaceCreateDeviceRGB())
        let brightness = Double(Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2])) / (3 * 255)
        if dark { XCTAssertLessThan(brightness, 0.45, "Settings must render dark") }
        else { XCTAssertGreaterThan(brightness, 0.65, "Settings must render light") }
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

final class RuntimeUITests: XCTestCase {
    func testIdleForegroundAndBackgroundResume() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["app.settings"].waitForExistence(timeout: 15))
        print("RUNTIME_SAMPLE foreground_start \(Date().timeIntervalSince1970)")
        // Span the minute refresh boundary so a restarted task loop is observable
        // in the companion CPU/notification trace, rather than only at launch.
        waitWhileIdle(seconds: 70)
        XCTAssertEqual(app.state, .runningForeground)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        print("RUNTIME_SAMPLE background_start \(Date().timeIntervalSince1970)")
        waitWhileIdle(seconds: 75)
        print("RUNTIME_SAMPLE background_state \(app.state.rawValue)")
        XCTAssertTrue([XCUIApplication.State.runningBackground, .runningBackgroundSuspended].contains(app.state))
        print("RUNTIME_SAMPLE background_end \(Date().timeIntervalSince1970)")
        app.activate()
        XCTAssertTrue(app.buttons["app.settings"].waitForExistence(timeout: 10))
    }

    private func waitWhileIdle(seconds: TimeInterval) {
        // Keep the test runner's run loop free to receive application-state updates.
        let elapsed = expectation(description: "Idle observation window")
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { elapsed.fulfill() }
        wait(for: [elapsed], timeout: seconds + 5)
    }
}
