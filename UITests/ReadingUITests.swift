import XCTest

final class ReadingUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ args: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = args
        app.launch()
        return app
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testKahfFromHomeToExplanation() {
        let app = launch(["-lastPosition", ""])
        XCTAssertTrue(app.buttons["done-18"].waitForExistence(timeout: 20))
        shot("01-home")
        app.buttons["done-18"].tap()
        let open = app.buttons["open-section-0"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        shot("02-map")
        open.tap()
        let ayah = app.descendants(matching: .any)["ayah-1"]
        XCTAssertTrue(ayah.waitForExistence(timeout: 10))
        shot("03-reader")
        ayah.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.97)).tap()
        XCTAssertTrue(app.staticTexts["الآية ١"].waitForExistence(timeout: 5))
        shot("04-tafsir")
        app.buttons["التالية"].tap()
        XCTAssertTrue(app.staticTexts["الآية ٢"].waitForExistence(timeout: 5))
        let full = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "الشرح الكامل")).firstMatch
        XCTAssertTrue(full.exists)
        full.tap()
        XCTAssertTrue(app.buttons["إخفاء الشرح الكامل"].waitForExistence(timeout: 5))
        for _ in 0..<7 { app.buttons["التالية"].tap() }          // من المقطع الأول إلى الثاني
        XCTAssertTrue(app.staticTexts["الآية ٩"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["ayah-9"].exists)
        shot("05-next-section")
        app.buttons["إغلاق"].tap()
        XCTAssertTrue(app.staticTexts["الآية ٩"].waitForNonExistence(timeout: 5))
    }

    func testIncompleteSurah() {
        let app = launch(["-open", "2:255"])
        let ayah = app.descendants(matching: .any)["ayah-255"]
        XCTAssertTrue(ayah.waitForExistence(timeout: 20))
        XCTAssertTrue(ayah.isHittable)
        shot("06-baqarah-255")
        ayah.tap()
        XCTAssertTrue(app.staticTexts["لم يُضف شرح هذه السورة بعد."].waitForExistence(timeout: 5))
        shot("07-no-tafsir")
        app.terminate()
        let again = launch()
        XCTAssertTrue(again.buttons["resume"].waitForExistence(timeout: 20))
        XCTAssertTrue(again.buttons["resume"].label.contains("البقرة"))
        shot("08-resume")
    }

    func testPronounSheets() {
        for (name, open, sheet) in [("09-pronoun", "18:9", "pronoun:14:1"), ("10-many", "18:17", "tafsir:17"), ("11-opinions", "18:21", "pronoun:21:0"),
                                    ("12-kafirun", "109:1", "pronoun:3:0")] {
            let app = launch(["-open", open, "-openSheet", sheet])
            XCTAssertTrue(app.buttons["إغلاق"].waitForExistence(timeout: 20), name)
            shot(name)
            app.terminate()
        }
        for (name, open) in [("13-ikhlas", "112:1"), ("14-nas", "114:1"), ("15-kahf-end", "18:110"), ("16-naba", "78:1")] {
            let app = launch(["-open", open])
            XCTAssertTrue(app.descendants(matching: .any)["ayah-\(open.split(separator: ":")[1])"].waitForExistence(timeout: 20), name)
            shot(name)
            app.terminate()
        }
    }

    func testDarkAndLargeText() {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        let app = launch(["-open", "18:14", "-openSheet", "pronoun:14:1", "-quranFontSize", "40",
                          "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        XCTAssertTrue(app.buttons["إغلاق"].waitForExistence(timeout: 20))
        XCUIDevice.shared.appearance = .dark
        Thread.sleep(forTimeInterval: 3)
        shot("17-dark-large")
        app.terminate()
        let normal = launch(["-open", "18:21", "-openSheet", "pronoun:21:2"])
        XCTAssertTrue(normal.buttons["إغلاق"].waitForExistence(timeout: 20))
        shot("18-dark")
    }
}
