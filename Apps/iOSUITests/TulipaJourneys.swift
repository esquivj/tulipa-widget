import XCTest

/// Tulipa's journeys, driven the way a person uses the app: open it, look, tap, swipe. The verify-tulipa skill runs them
/// on a simulator of its own and exports what each one keeps: a screenshot and the accessibility tree of each state.
@MainActor
final class TulipaJourneys: XCTestCase {
    /// The plate: today's bloom and 24-hour line, the day, one line per tool, and when the numbers were last updated.
    func testPlate() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["Widgets"].waitForExistence(timeout: 20), "the plate shows its Widgets link")
        let day = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", Self.day)).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 20), "the plate names a day, so it isn't waiting for the mini")
        keep(app, as: "plate")
    }

    /// The Widgets sheet: every widget as it looks now, one page at a time, each with where it goes and how to add it.
    func testWidgetsSheet() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let link = app.buttons["Widgets"]
        XCTAssertTrue(link.waitForExistence(timeout: 20), "the plate shows its Widgets link")
        link.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5), "the sheet opens with its Close button")
        try page(app, "Medium", as: "widgets-medium")
        turn(app, forward: false)
        try page(app, "Small", as: "widgets-small")
        for (name, kept) in [("Medium", nil), ("Large", "widgets-large"), ("Week", "widgets-week"), ("Tulipa", "widgets-lock-screen"),
                             ("Usage Left", "widgets-usage-left"), ("Week", "widgets-week-lock-screen")] {
            turn(app, forward: true)
            try page(app, name, as: kept)
        }
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5), "Close dismisses the sheet")
        XCTAssertTrue(link.isHittable, "the plate is back, Widgets link and all")
    }

    /// The Home Screen widget, placed at medium the way the sheet's how-to tells a person to. It fetches and draws
    /// its own numbers; the drawing isn't in the accessibility tree, so the screenshot and the script's check of the
    /// extension's saved snapshot prove it.
    func testHomeScreenWidget() throws {
        continueAfterFailure = false
        let springboard = homeScreen()
        try openGallery(springboard)
        springboard.swipeLeft()
        tap(springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch,
            "Tulipa's sizes end in Add Widget")
        tap(springboard.buttons["Done"], "Done leaves editing")
        let widget = springboard.icons.matching(NSPredicate(format: "identifier == 'Tulipa' AND value == 'Widget'"))
        XCTAssertTrue(widget.firstMatch.waitForExistence(timeout: 10), "the Home Screen holds a Tulipa widget")
        let frame = widget.firstMatch.frame
        XCTAssertGreaterThan(frame.width, frame.height * 1.5, "the widget is the wide one, medium")
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "the widget fetches and draws")], timeout: 15)
        keep(springboard, as: "home-widget")
    }

    /// The Week widget, placed at medium the way the sheet's how-to tells a person to: Tulipa's widgets in the
    /// gallery, swiped on to Week's. Its drawing isn't in the accessibility tree either, so the screenshot and the
    /// script's checks of the extension prove it.
    func testWeekWidget() throws {
        continueAfterFailure = false
        let springboard = homeScreen()
        // Any medium widget already placed, such as home-widget's, so the check counts only the new one.
        let widgets = springboard.icons.matching(NSPredicate(format: "value == 'Widget'"))
        let wide = { widgets.allElementsBoundByIndex.filter { $0.frame.width > $0.frame.height * 1.5 }.count }
        let before = wide()
        try openGallery(springboard)
        // Tulipa's three sizes come first, then the Week widget's, small first.
        let week = springboard.staticTexts["Week"]
        for _ in 0..<6 where !(week.exists && week.isHittable) {
            springboard.swipeLeft()
            _ = week.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(week.isHittable, "Tulipa's widgets in the gallery go on to Week")
        springboard.swipeLeft()
        keep(springboard, as: "week-gallery")
        tap(springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch,
            "Week's sizes end in Add Widget")
        tap(springboard.buttons["Done"], "Done leaves editing")
        let placed = NSPredicate { _, _ in wide() == before + 1 }
        wait(for: [expectation(for: placed, evaluatedWith: nil)], timeout: 10)
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "the widget fetches and draws")], timeout: 15)
        keep(springboard, as: "week-widget")
    }

    /// Opens Tulipa once, then goes to the Home Screen.
    private func homeScreen() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["Widgets"].waitForExistence(timeout: 20), "the app is up")
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(springboard.icons.firstMatch.waitForExistence(timeout: 10), "the Home Screen shows")
        return springboard
    }

    /// The widget gallery at Tulipa's widgets, as the sheet's how-to says: touch and hold, Edit, Add Widget, and search
    /// for Tulipa.
    private func openGallery(_ springboard: XCUIApplication) throws {
        let icon = try XCTUnwrap(springboard.icons.allElementsBoundByIndex.first { $0.isHittable }, "an icon on screen")
        icon.press(forDuration: 1.5)
        tap(springboard.buttons["Edit Home Screen"], "the icon's menu offers Edit Home Screen")
        tap(springboard.buttons["Edit"], "editing the Home Screen shows Edit")
        tap(springboard.buttons["Add Widget"], "Edit offers Add Widget")
        let search = springboard.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the widget gallery has a search field")
        search.tap()
        search.typeText("Tulipa")
        tap(springboard.cells["Tulipa"], "the gallery lists Tulipa")
    }

    private func tap(_ element: XCUIElement, _ step: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), step)
        element.tap()
    }

    /// Drags the sheet's page across 90% of its how-to line, the page's widest text, then holds before letting go.
    /// iOS lets the page scroll only once it has ruled the touch out as a system gesture, and a busy simulator can take
    /// longer than a quick swipe's 0.2 s to decide, which left the page where it was. Held, the touch is still
    /// down when the page starts to follow it, and past half the page it turns. Only the page on screen is in the
    /// accessibility tree.
    private func turn(_ app: XCUIApplication, forward: Bool) {
        let howTo = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Touch and hold")).firstMatch
        let left = howTo.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
        let right = howTo.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
        let (from, to) = forward ? (right, left) : (left, right)
        from.press(forDuration: 0, thenDragTo: to, withVelocity: XCUIGestureVelocity(500), thenHoldForDuration: 0.8)
    }

    /// Waits for the page named `name` to be the one on screen, then keeps it unless `kept` is nil.
    private func page(_ app: XCUIApplication, _ name: String, as kept: String?) throws {
        let title = app.staticTexts[name]
        let shown = NSPredicate { _, _ in title.exists && title.isHittable }
        wait(for: [expectation(for: shown, evaluatedWith: nil)], timeout: 5)
        if let kept { keep(app, as: kept) }
    }

    private func keep(_ app: XCUIApplication, as name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "\(name)-accessibility"
        tree.lifetime = .keepAlways
        add(tree)
    }

    /// "Sunday, 1 November": the plate's day, which only a plate with numbers shows.
    private static let day = "^(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday), [0-9]{1,2} [A-Z][a-z]+$"
}
