import XCTest
import CoreImage

final class QoriTajwidUITests: XCTestCase {
    func testReadingBackgroundPersistsAcrossReaderLayouts() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["VIRD_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-app.appearance", "dark", "-qori.selected", "1"]
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        app.buttons["Qori sozlamalari"].tap()
        for (choice, mode, rgb) in [("green", "Mushaf", [215, 228, 212]),
                                    ("paper", "Oyatma-oyat", [242, 228, 198]),
                                    ("black", "Mushaf", [25, 28, 27])] {
            let swatch = app.buttons["qori.background." + choice]
            swatch.tap()
            XCTAssertTrue(swatch.isSelected)
            app.buttons[mode].tap()
            let preview = XCTAttachment(screenshot: app.screenshot())
            preview.name = "Fon-" + choice
            preview.lifetime = .keepAlways
            add(preview)
            app.buttons["Yopish"].tap()
            app.buttons["qori.surah.1"].tap()
            let readerID = mode == "Mushaf" ? "qori.mushaf.1" : "qori.byVerse.list"
            XCTAssertTrue(app.descendants(matching: .any)[readerID].firstMatch.waitForExistence(timeout: 5))
            let shot = app.screenshot()
            let screen = CIImage(cgImage: try XCTUnwrap(shot.image.cgImage))
            let x = screen.extent.width * 0.015
            let y = screen.extent.height * 0.45
            var pixel = [UInt8](repeating: 0, count: 4)
            CIContext().render(screen, toBitmap: &pixel, rowBytes: 4,
                               bounds: CGRect(x: floor(x), y: floor(y), width: 1, height: 1),
                               format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            for i in 0..<3 { XCTAssertEqual(Int(pixel[i]), rgb[i], accuracy: 3, choice + " " + mode) }
            app.terminate()
            app.launch()
            app.tabBars.buttons["Qori"].tap()
            app.buttons["Qori sozlamalari"].tap()
            XCTAssertTrue(swatch.isSelected)
        }
    }

    func testLibraryCardSpacing() {
        let app = XCUIApplication()
        app.launchEnvironment["VIRD_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-qori.lastVerse", "2:1", "-qori.selected", "1,2"]
        app.launch()
        app.tabBars.buttons["Qori"].tap()

        let bar = app.navigationBars["Qori"]
        let resume = app.buttons["qori.resume"]
        let plan = app.buttons["qori.vird"]
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        XCTAssertEqual(resume.frame.minY - bar.frame.maxY, 16, accuracy: 1)
        XCTAssertEqual(plan.frame.minY - resume.frame.maxY, 12, accuracy: 1)
        XCTAssertEqual(resume.frame.minX - bar.frame.minX, 16, accuracy: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Qori-masofalar"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func jump(to verse: Int, in app: XCUIApplication, reader: XCUIElement) {
        reader.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.48)).tap()
        app.buttons["Oyatga o‘tish"].tap()
        let field = app.textFields["Oyat raqami"]
        field.tap()
        XCTAssertFalse(app.buttons["O‘tish"].isEnabled)
        field.typeText(String(verse))
        app.buttons["O‘tish"].tap()
    }

    func testMushafRecitationFollowsTheSelectedVerse() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["VIRD_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-qori.selected", "1", "-qori.readingLayout", "Mushaf",
                               "-qori.mushafVerseStart", "newLine", "-qori.arabicSize", "30",
                               "-qori.mushafAlignment", "right"]
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        app.buttons["qori.surah.1"].tap()
        let reader = app.descendants(matching: .any)["qori.mushaf.1"].firstMatch
        XCTAssertTrue(reader.waitForExistence(timeout: 8))
        let second = app.buttons["qori.listen.1.2"]
        XCTAssertFalse(second.exists)
        func selectLine(_ y: CGFloat) {
            reader.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0))
                .withOffset(CGVector(dx: 0, dy: y)).press(forDuration: 0.8)
        }
        selectLine(95)
        XCTAssertTrue(second.waitForExistence(timeout: 4))
        XCTAssertEqual(second.label, "Fotiha · 2-oyatni tinglash")
        XCTAssertTrue(app.buttons["qori.bookmark.save"].isEnabled)
        let panel = XCTAttachment(screenshot: app.screenshot())
        panel.name = "Mushaf-tinglash"
        panel.lifetime = .keepAlways
        add(panel)
        second.tap()
        XCTAssertEqual(second.label, "Qiroatni to‘xtatish")
        second.tap()
        XCTAssertEqual(second.label, "Fotiha · 2-oyatni tinglash")
        selectLine(152)
        let third = app.buttons["qori.listen.1.3"]
        XCTAssertTrue(third.waitForExistence(timeout: 4))
        XCTAssertFalse(second.exists)
        XCTAssertEqual(third.label, "Fotiha · 3-oyatni tinglash")
        app.buttons["qori.bookmark.save"].tap()
        XCTAssertFalse(third.exists)
        selectLine(152)
        XCTAssertFalse(app.buttons["qori.bookmark.save"].isEnabled)
        XCTAssertTrue(third.isHittable)
        app.buttons["Yopish"].tap()
        XCTAssertFalse(third.exists)
    }

    func testTranslationBookmarkAndResumeAtBaqara183() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["VIRD_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-qori.selected", "2", "-qori.readingLayout", "Oyatma-oyat",
                               "-qori.showTranslation", "YES", "-qori.script", "Usmoniy"]
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        app.buttons["qori.surah.2"].tap()
        let reader = app.scrollViews["qori.byVerse.list"]
        jump(to: 3, in: app, reader: reader)
        let note = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Ушбу оятда")).firstMatch
        let toggle = app.buttons["qori.note.2.3"]
        XCTAssertTrue(toggle.isHittable)
        XCTAssertFalse(note.exists)
        toggle.tap()
        XCTAssertTrue(note.isHittable)
        toggle.tap()
        jump(to: 183, in: app, reader: reader)
        let bookmark = app.buttons["qori.bookmark.2.183"]
        XCTAssertTrue(bookmark.isHittable)
        bookmark.tap()
        XCTAssertEqual(bookmark.value as? String, "Saqlangan")
        app.terminate()
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        let resume = app.buttons["qori.resume"]
        XCTAssertTrue(resume.label.contains("Baqara · 183-oyat"))
        resume.tap()
        XCTAssertTrue(bookmark.waitForExistence(timeout: 5))
        XCTAssertTrue(bookmark.isHittable)
        XCTAssertEqual(bookmark.value as? String, "Saqlangan")
    }

    func testOpenUnselectedSurahAndResumeMushafAfterScrolling() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["VIRD_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-qori.selected", "1", "-qori.readingLayout", "Mushaf"]
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        app.buttons["Barcha suralar"].tap()
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("baq")
        app.buttons["qori.open.2"].tap()
        let reader = app.descendants(matching: .any)["qori.mushaf.2"].firstMatch
        XCTAssertTrue(reader.waitForExistence(timeout: 6))
        jump(to: 183, in: app, reader: reader)
        reader.swipeUp()
        let rail = app.descendants(matching: .any)["qori.mushaf.verseRail"].firstMatch
        let visible = try XCTUnwrap(Int((rail.value as? String ?? "").components(separatedBy: " / ")[0]))
        XCTAssertGreaterThan(visible, 183)
        returnToLibrary(app)
        XCTAssertFalse(app.buttons["qori.surah.2"].exists)
        let resume = app.buttons["qori.resume"]
        XCTAssertTrue(resume.label.contains("Baqara · \(visible)-oyat"), "Saved \(resume.label), expected \(visible)")
        resume.tap()
        XCTAssertTrue(reader.waitForExistence(timeout: 6))
        reader.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.55)).tap()
        XCTAssertEqual(app.buttons["Oyatga o‘tish"].value as? String, "\(visible)-oyat")
    }

    func testBaqaraShowsMushafPageNumberAfterVerseFive() {
        continueAfterFailure = false
        let app = XCUIApplication()
        for layout in ["Mushaf", "Oyatma-oyat"] {
            app.launchArguments = ["-qori.selected", "2", "-qori.readingLayout", layout,
                                   "-qori.arabicSize", "24", "-qori.showTranslation", "NO"]
            app.launch()
            app.tabBars.buttons["Qori"].tap()
            app.buttons["qori.surah.2"].tap()
            if layout == "Mushaf" {
                let page = app.descendants(matching: .any)["qori.mushaf.2"].firstMatch
                XCTAssertTrue(page.waitForExistence(timeout: 8))
                XCTAssertTrue(page.label.contains("ٱلْمُفْلِحُونَ\nصفحة 2\nإِنَّ"))
            } else {
                let footer = app.staticTexts["2-sahifa"]
                let list = app.scrollViews["qori.byVerse.list"]
                XCTAssertTrue(list.waitForExistence(timeout: 8))
                for _ in 0..<5 where !footer.isHittable { list.swipeUp(velocity: .slow) }
                XCTAssertTrue(footer.isHittable)
            }
            let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            capture.name = "Baqara-sahifa-2-" + layout
            capture.lifetime = .keepAlways
            add(capture)
            app.terminate()
        }
    }

    func testDarkAppearanceInBothReadingLayouts() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["VIRD_UI_TEST_SESSION"] = UUID().uuidString
        app.launchArguments = ["-qori.selected", "67", "-qori.script", "Usmoniy",
                               "-qori.showTranslation", "YES"]
        app.launch()
        app.buttons["app.settings"].tap()
        let appearance = app.segmentedControls["settings.appearance"]
        appearance.buttons["Yorug‘"].tap()
        appearance.buttons["Qorong‘i"].tap()
        XCTAssertTrue(appearance.buttons["Qorong‘i"].isSelected)
        app.buttons["Yopish"].tap()
        app.tabBars.buttons["Qori"].tap()
        app.buttons["Qori sozlamalari"].tap()
        app.buttons["Oyatma-oyat"].tap()
        app.buttons["Yopish"].tap()
        app.buttons["qori.surah.67"].tap()
        for layout in ["Oyatma-oyat", "Mushaf"] {
            let mushaf = layout == "Mushaf"
            let reader = app.descendants(matching: .any)[mushaf ? "qori.mushaf.67" : "qori.byVerse.list"].firstMatch
            XCTAssertTrue(reader.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["qori.reader.back"].waitForNonExistence(timeout: 6))
            let shot = app.screenshot()
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = "Qorong‘i-Mulk-" + layout
            attachment.lifetime = .keepAlways
            add(attachment)

            // Sample Arabic only. Translations, controls and the opening image can
            // otherwise make a black-on-black passage appear to pass a contrast check.
            let arabic = mushaf ? reader : app.descendants(matching: .any)["qori.tajwid.67.2"].firstMatch
            let rect = arabic.frame.insetBy(dx: 12, dy: arabic.frame.height * (mushaf ? 0.32 : 0.1))
            let image = try XCTUnwrap(shot.image.cgImage)
            let scale = CGFloat(image.width) / app.frame.width
            let crop = try XCTUnwrap(image.cropping(to: rect.applying(CGAffineTransform(scaleX: scale, y: scale))))
            let gray = try XCTUnwrap(CGContext(data: nil, width: crop.width, height: crop.height,
                                               bitsPerComponent: 8, bytesPerRow: crop.width,
                                               space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
            gray.draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
            let count = crop.width * crop.height
            let pixels = UnsafeBufferPointer(start: gray.data!.assumingMemoryBound(to: UInt8.self), count: count)
            XCTAssertGreaterThan(pixels.filter { $0 < 65 }.count, count / 2, layout)
            XCTAssertGreaterThan(pixels.filter { $0 > 180 }.count, count / 100, layout)
            if !mushaf {
                reader.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.35)).tap()
                app.buttons["qori.reader.settings"].tap()
                app.buttons["Mushaf"].tap()
                app.buttons["Yopish"].tap()
            }
        }
    }

    func testClockRemainsReadableWhileReading() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        for theme in ["dark", "light"] {
            for layout in ["Mushaf", "Oyatma-oyat"] {
                app.launchArguments = ["-app.appearance", theme, "-qori.selected", "2", "-qori.readingLayout", layout]
                app.launch()
                app.tabBars.buttons["Qori"].tap()
                app.buttons["qori.surah.2"].tap()
                let pageID = layout == "Mushaf" ? "qori.mushaf.2" : "qori.byVerse.list"
                XCTAssertTrue(app.descendants(matching: .any)[pageID].firstMatch.waitForExistence(timeout: 8))
                let back = app.buttons["qori.reader.back"]
                let idle = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: back)
                XCTAssertEqual(XCTWaiter.wait(for: [idle], timeout: 6), .completed)
                let screenshot = XCUIScreen.main.screenshot()
                let attachment = XCTAttachment(screenshot: screenshot)
                attachment.name = "Soat-" + layout + "-" + theme
                attachment.lifetime = .keepAlways
                add(attachment)
                let screen = CIImage(cgImage: try XCTUnwrap(screenshot.image.cgImage))
                // Sample only the system clock, to the left of the camera cutout in portrait.
                let clock = CGRect(x: screen.extent.width * 0.04, y: screen.extent.height * 0.945,
                                   width: screen.extent.width * 0.27, height: screen.extent.height * 0.047).integral
                let context = CIContext()
                func brightness(_ filter: String) -> Double {
                    let extreme = screen.applyingFilter(filter, parameters: [kCIInputExtentKey: CIVector(cgRect: clock)])
                    var pixel = [UInt8](repeating: 0, count: 4)
                    context.render(extreme, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                                   format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
                    return Double(Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2])) / (3 * 255)
                }
                XCTAssertGreaterThan(brightness("CIAreaMaximum") - brightness("CIAreaMinimum"), 0.55, layout + " " + theme)
                app.terminate()
            }
        }
    }

    func testSearchSurahsByNumberAndName() {
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        app.buttons["Barcha suralar"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("114")
        let nos = app.buttons["qori.selection.114"]
        let baqara = app.buttons["qori.selection.2"]
        XCTAssertTrue(nos.waitForExistence(timeout: 3))
        XCTAssertTrue(nos.label.contains("Nos"))
        XCTAssertFalse(baqara.exists)
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "baq")
        XCTAssertTrue(baqara.waitForExistence(timeout: 3))
        XCTAssertTrue(baqara.label.contains("Baqara"))
        XCTAssertFalse(nos.exists)
        let originalSelection = baqara.value as? String
        baqara.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        XCTAssertEqual(search.value as? String, "baq")
        XCTAssertNotEqual(baqara.value as? String, originalSelection)
        baqara.tap()
        search.tap()
        search.typeText("zzz")
        XCTAssertTrue(app.staticTexts["Sura topilmadi"].waitForExistence(timeout: 3))
        app.buttons["Qidiruvni tozalash"].tap()
        XCTAssertTrue(app.buttons["qori.selection.1"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        app.buttons["Yopish"].tap()
        XCTAssertTrue(app.navigationBars["Qori"].waitForExistence(timeout: 3))
    }

    func testBaqaraVerseRailTracksScrollAndJumpsOnRelease() throws {
        try checkBaqaraRail(mushaf: true)
    }

    func testBaqaraVerseListRailTracksScrollAndJumpsOnRelease() throws {
        try checkBaqaraRail(mushaf: false)
    }

    private func returnToLibrary(_ app: XCUIApplication) {
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.015, dy: 0.5))
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5))
        left.press(forDuration: 0.05, thenDragTo: right)
        XCTAssertTrue(app.navigationBars["Qori"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Qori"].isHittable)
    }

    private func checkBaqaraRail(mushaf: Bool) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-qori.selected", "2", "-qori.readingLayout", mushaf ? "Mushaf" : "Oyatma-oyat",
                               "-qori.mushafAlignment", "justified", "-qori.mushafVerseStart", "continuous",
                               "-qori.script", "Usmoniy"]
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        app.buttons["qori.surah.2"].tap()
        let page = app.descendants(matching: .any)[mushaf ? "qori.mushaf.2" : "qori.byVerse.list"].firstMatch
        let rail = app.descendants(matching: .any)[mushaf ? "qori.mushaf.verseRail" : "qori.byVerse.verseRail"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        let back = app.buttons["qori.reader.back"]
        XCTAssertTrue(back.isHittable)
        XCTAssertFalse(app.navigationBars.firstMatch.exists)
        let hiddenBack = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: back)
        XCTAssertEqual(XCTWaiter.wait(for: [hiddenBack], timeout: 5), .completed)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertFalse(app.staticTexts["2-sura · 286 oyat"].exists)
        XCTAssertGreaterThan(page.frame.maxY, app.frame.maxY - 50)
        XCTAssertGreaterThan(page.frame.width, app.frame.width - 8)
        XCTAssertFalse(rail.exists)
        let edge = page.coordinate(withNormalizedOffset: CGVector(dx: 0.07, dy: 0.75))
        let above = page.coordinate(withNormalizedOffset: CGVector(dx: 0.07, dy: 0.25))
        edge.press(forDuration: 0.05, thenDragTo: above)
        XCTAssertTrue(rail.exists)
        XCTAssertNotEqual(rail.value as? String, "1 / 286")

        let track = rail.frame
        XCTAssertLessThan(abs(track.minX - page.frame.minX), 2)
        func position(_ verse: Int) -> XCUICoordinate {
            let y = track.minY + 14 + (track.height - 28) * CGFloat(verse - 1) / 285
            return app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: track.minX + 9, dy: y))
        }
        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = (mushaf ? "Mushaf" : "Oyatma-oyat") + name
            image.lifetime = .keepAlways
            add(image)
        }
        position(1).press(forDuration: 0.2, thenDragTo: position(183))
        XCTAssertEqual(rail.value as? String, "183 / 286")
        if !mushaf { XCTAssertTrue(app.staticTexts["qori.tajwid.2.183"].firstMatch.isHittable) }
        capture("-surishda")
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: rail)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 5), .completed)
        capture("-oqishda")

        page.swipeUp()
        let value = try XCTUnwrap(rail.value as? String)
        XCTAssertGreaterThan(try XCTUnwrap(Int(value.components(separatedBy: " / ")[0])), 183)
        position(183).press(forDuration: 0.2, thenDragTo: position(286))
        XCTAssertEqual(rail.value as? String, "286 / 286")
        position(286).press(forDuration: 0.2, thenDragTo: position(1))
        XCTAssertEqual(rail.value as? String, "1 / 286")
        if mushaf {
            page.tap()
            XCTAssertTrue(back.isHittable)
            capture("-ortga")
            back.tap()
            XCTAssertTrue(app.navigationBars["Qori"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.tabBars.buttons["Qori"].isHittable)
        } else {
            returnToLibrary(app)
        }
    }

    func testReadingHeaderOnTapInSurahAndXatm() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["VIRD_UI_TEST_SESSION"] = UUID().uuidString
        app.launchEnvironment["VIRD_UI_TEST_BACKLOG"] = "daily"
        for layout in ["Oyatma-oyat", "Mushaf"] {
            app.launchArguments = ["-qori.selected", "67",
                                   "-qori.readingLayout", layout, "-qori.showTranslation", "YES"]
            app.launch()
            app.tabBars.buttons["Qori"].tap()
            for isXatm in [false, true] {
                if isXatm {
                    app.buttons["qori.vird"].tap()
                    app.buttons["vird.today"].tap()
                } else {
                    app.buttons["qori.surah.67"].tap()
                }
                let readerID = layout == "Oyatma-oyat" ? "qori.byVerse.list" : (isXatm ? "vird.mushaf.9" : "qori.mushaf.67")
                let reader = app.descendants(matching: .any)[readerID].firstMatch
                XCTAssertTrue(reader.waitForExistence(timeout: 6))
                let settings = app.buttons["qori.reader.settings"]
                XCTAssertTrue(settings.waitForNonExistence(timeout: 6))
                reader.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.36)).tap()
                XCTAssertTrue(settings.isHittable)
                let title = isXatm ? "Baqara" : "Mulk"
                XCTAssertTrue(app.staticTexts[title].isHittable)
                if !isXatm { XCTAssertTrue(app.buttons["Oyatga o‘tish"].isHittable) }
                if isXatm && layout == "Oyatma-oyat" { XCTAssertTrue(app.staticTexts["9-sahifa"].isHittable) }
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "\(layout)-\(isXatm ? "xatm" : "mulk")-panel"
                shot.lifetime = .keepAlways
                add(shot)
                reader.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.36)).tap()
                settings.tap()
                XCTAssertTrue(app.navigationBars["O‘qish sozlamalari"].exists)
                app.buttons["Yopish"].tap()
                reader.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.36)).tap()
                app.buttons["qori.reader.back"].tap()
                XCTAssertTrue(app.buttons[isXatm ? "vird.today" : "qori.vird"].waitForExistence(timeout: 5))
            }
            app.terminate()
        }
    }

    func testMulkBackButtonRespondsAcrossItsTouchTarget() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-qori.selected", "67", "-qori.readingLayout", "Mushaf"]
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        let row = app.buttons["qori.surah.67"]
        let page = app.descendants(matching: .any)["qori.mushaf.67"].firstMatch
        let back = app.buttons["qori.reader.back"]
        row.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        for offset in [CGVector(dx: 0.80, dy: 0.25), CGVector(dx: 0.12, dy: 0.65)] {
            row.tap()
            XCTAssertTrue(page.waitForExistence(timeout: 5))
            XCTAssertTrue(back.waitForNonExistence(timeout: 6))
            page.swipeUp()
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
            XCTAssertTrue(back.waitForExistence(timeout: 2))
            XCTAssertTrue(back.waitForNonExistence(timeout: 5))
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
            XCTAssertGreaterThanOrEqual(back.frame.width, 44)
            XCTAssertGreaterThanOrEqual(back.frame.height, 44)
            back.coordinate(withNormalizedOffset: offset).tap()
            XCTAssertTrue(app.navigationBars["Qori"].waitForExistence(timeout: 4))
        }
    }

    func testMulkDrawsMarksBeyondTheTextMargins() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-qori.selected", "67", "-qori.readingLayout", "Mushaf",
                               "-qori.mushafAlignment", "justified", "-qori.mushafVerseStart", "continuous",
                               "-qori.arabicSize", "30", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        app.buttons["qori.surah.67"].tap()
        let page = app.descendants(matching: .any)["qori.mushaf.67"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["qori.reader.back"].waitForNonExistence(timeout: 6))

        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "Mulk-toliq-ekran"
        attachment.lifetime = .keepAlways
        add(attachment)
        let screen = CIImage(cgImage: try XCTUnwrap(shot.image.cgImage))
        let scale = screen.extent.width / app.frame.width
        let pageRect = CGRect(x: page.frame.minX * scale, y: screen.extent.height - page.frame.maxY * scale,
                              width: page.frame.width * scale, height: page.frame.height * scale)
        let image = screen.cropped(to: pageRect).transformed(by: .init(translationX: -pageRect.minX, y: -pageRect.minY))
        let width = image.extent.width, height = image.extent.height
        // At 30 pt the first line of Mulk has tall marks above its line box,
        // and right-aligned words have ink beyond the 12 pt layout margin.
        // The 51 pt opening image and 6 pt paragraph gap precede the verse.
        let verseOffset: CGFloat = 51 + 6
        let opening = CGRect(x: width * 0.3, y: height - 52 * scale, width: width * 0.4, height: 30 * scale)
        let top = CGRect(x: width * 0.2, y: height - (verseOffset + 12) * scale,
                         width: width * 0.6, height: 12 * scale)
        let right = CGRect(x: width - 12 * scale, y: height * 0.15, width: 11 * scale, height: height * 0.75)
        let context = CIContext()
        for (edge, rect) in [("opening", opening), ("top", top), ("right", right)] {
            let sample = image.applyingFilter("CIAreaMinimum", parameters: [kCIInputExtentKey: CIVector(cgRect: rect)])
            var rgba = [UInt8](repeating: 255, count: 4)
            context.render(sample, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            XCTAssertLessThan(rgba.prefix(3).min()!, 175, "Missing glyph ink at the " + edge + " text margin")
        }
    }

    func testScrollingYosinWithCenteredContinuousVerses() {
        let app = XCUIApplication()
        app.launchArguments = ["-qori.selected", "36", "-qori.readingLayout", "Mushaf",
                               "-qori.mushafAlignment", "center", "-qori.mushafVerseStart", "continuous"]
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        let row = app.buttons["qori.surah.36"]
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        row.tap()
        let page = app.descendants(matching: .any)["qori.mushaf.36"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 8))
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            page.swipeUp()
        }
    }

    func testTajwidInSelectedSurahs() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-qori.selected", "1,114", "-qori.script", "Usmoniy", "-qori.readingLayout", "Oyatma-oyat"]
        app.launch()
        app.tabBars.buttons["Qori"].tap()
        for (name, surah) in [("Fotiha", 1), ("Nos", 114)] {
            let row = app.buttons["qori.surah.\(surah)"]
            XCTAssertTrue(row.waitForExistence(timeout: 8))
            XCTAssertFalse(app.buttons["qori.tajwidSample"].exists)
            row.tap()
            let verse = app.staticTexts["qori.tajwid.\(surah).1"]
            XCTAssertTrue(verse.waitForExistence(timeout: 6))
            XCTAssertFalse(verse.label.isEmpty)
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Qori-\(name)"
            capture.lifetime = .keepAlways
            add(capture)
            returnToLibrary(app)
        }
    }
    func testMushafFromReaderSettings() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-qori.selected", "1,2", "-qori.script", "Imloviy"]
        app.launch()
        func openSurah(_ id: Int) {
            app.tabBars.buttons["Qori"].tap()
            let row = app.buttons["qori.surah.\(id)"]
            XCTAssertTrue(row.waitForExistence(timeout: 8))
            row.tap()
        }
        app.tabBars.buttons["Qori"].tap()
        app.buttons["Qori sozlamalari"].tap()
        let layout = app.segmentedControls.containing(.button, identifier: "Oyatma-oyat").firstMatch
        let byVerse = layout.buttons["Oyatma-oyat"]
        let mushaf = layout.buttons["Mushaf"]
        byVerse.tap()
        byVerse.press(forDuration: 0.15, thenDragTo: mushaf)
        XCTAssertTrue(mushaf.isSelected)
        XCTAssertTrue(app.buttons["Mishari Alafasiy"].exists)
        XCTAssertTrue(app.buttons["Mahmud Xalil Husariy"].exists)
        let sample = app.staticTexts["qori.tajwid.1.1"]
        for alignment in ["O‘ngga", "O‘rtaga", "To‘liq"] {
            for start in ["Davomidan", "Yangi qatordan"] {
                app.buttons[alignment].tap()
                app.buttons[start].tap()
                XCTAssertTrue(app.buttons[alignment].isSelected)
                XCTAssertTrue(app.buttons[start].isSelected)
                XCTAssertEqual(sample.label.components(separatedBy: "\n").count, start == "Davomidan" ? 1 : 3)
                if alignment == "To‘liq", start == "Davomidan" {
                    let image = XCTAttachment(screenshot: app.screenshot())
                    image.name = "Mushaf-Davomidan"
                    image.lifetime = .keepAlways
                    add(image)
                }
            }
        }
        XCTAssertLessThanOrEqual(app.staticTexts["Fotiha · 1–3-oyatlar"].frame.maxY, app.buttons["Mushaf"].frame.minY)
        let settings = XCTAttachment(screenshot: app.screenshot())
        settings.name = "Mushaf-Sozlamalar"
        settings.lifetime = .keepAlways
        add(settings)
        app.buttons["Yopish"].tap()
        openSurah(1)
        let page = app.descendants(matching: .any)["qori.mushaf.1"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["qori.reader.settings"].waitForNonExistence(timeout: 6))
        XCTAssertFalse(app.buttons["Qori sozlamalari"].exists)
        XCTAssertFalse(app.buttons["app.settings"].exists)
        XCTAssertTrue(page.label.contains("ٱلضَّآلِّينَ"))
        XCTAssertEqual(page.label.components(separatedBy: "\n").count, 7)
        XCTAssertFalse(app.buttons["1-oyatni tinglash"].exists)
        let passage = XCTAttachment(screenshot: app.screenshot())
        passage.name = "Mushaf-Fotiha"
        passage.lifetime = .keepAlways
        add(passage)

        app.terminate()
        app.launch()
        openSurah(2)
        let longPassage = app.descendants(matching: .any)["qori.mushaf.2"].firstMatch
        XCTAssertTrue(longPassage.waitForExistence(timeout: 10))
        longPassage.swipeUp()
        returnToLibrary(app)
        app.buttons["Qori sozlamalari"].tap()
        XCTAssertTrue(app.buttons["To‘liq"].isSelected)
        XCTAssertTrue(app.buttons["Yangi qatordan"].isSelected)
        app.buttons["Oyatma-oyat"].tap()
        XCTAssertLessThanOrEqual(app.staticTexts["Fotiha · 1-oyat"].frame.maxY, app.buttons["Oyatma-oyat"].frame.minY)
        let toggle = app.switches["Tarjimani ko‘rsatish"]
        if toggle.value as? String == "0" { toggle.tap() }
        let size = app.steppers.matching(NSPredicate(format: "label BEGINSWITH %@", "Tarjima kattaligi")).firstMatch
        let savedSize = size.label
        XCTAssertLessThan(toggle.frame.midY, size.frame.midY)
        toggle.tap()
        XCTAssertFalse(size.exists)
        toggle.tap()
        XCTAssertEqual(size.label, savedSize)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "Oyatma-oyat-Sozlamalar"
        image.lifetime = .keepAlways
        add(image)
        XCTAssertFalse(app.buttons["O‘rtaga"].exists)
        XCTAssertFalse(app.buttons["Yangi qatordan"].exists)
        app.buttons["Yopish"].tap()
        openSurah(2)
        XCTAssertTrue(app.buttons["1-oyatni tinglash"].waitForExistence(timeout: 8))
    }

}
