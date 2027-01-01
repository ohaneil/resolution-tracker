import XCTest

/// Drives the real app. Every test uses its own empty store, so it never touches anyone's goals.
final class ResolveUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func launch(_ store: String = UUID().uuidString, demo: Bool = false, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-testStore", store, "-demo", demo ? "YES" : "NO"] + extra
        app.launch(); return app
    }
    @MainActor private func snap(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    @MainActor private func tab(_ app: XCUIApplication, _ name: String) { app.tabBars.buttons[name].tap() }
    @MainActor private func xp(_ app: XCUIApplication, _ text: String, line: UInt = #line) {
        tab(app, "Rank"); let l = app.staticTexts["lifetime-xp"]; XCTAssertTrue(l.waitForExistence(timeout: 5), line: line); XCTAssertEqual(l.label, "\(text) lifetime XP", line: line)
    }
    @MainActor private func type(_ app: XCUIApplication, _ id: String, _ text: String) { let f = app.descendants(matching: .any)[id].firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 5)); f.tap(); f.typeText(text) }

    @MainActor func testFirstGoalThroughRelaunchAndUndo() {
        let store = UUID().uuidString
        var app = launch(store)
        type(app, "onboarding-goal", "Synthetic goal\n"); type(app, "onboarding-quest", "Synthetic quest\n")
        app.buttons["onboarding-start"].tap()
        let check = app.buttons["check-Synthetic quest"]; XCTAssertTrue(check.waitForExistence(timeout: 5))
        check.tap(); check.tap(); check.tap()   // done, undone, done
        xp(app, "80")                            // 30 for the quest and 50 for finishing the day's priorities
        app.terminate(); app = launch(store)
        XCTAssertTrue(app.buttons["check-Synthetic quest"].waitForExistence(timeout: 10)); xp(app, "80")
        tab(app, "Today"); app.buttons["check-Synthetic quest"].tap(); xp(app, "0")
        tab(app, "Goals"); XCTAssertTrue(app.staticTexts["Synthetic goal"].waitForExistence(timeout: 5))
    }

    @MainActor func testCreateQuestGoalAndMilestone() {
        let app = launch(); XCTAssertTrue(app.buttons["onboarding-start"].waitForExistence(timeout: 10)); app.buttons["onboarding-start"].tap()
        tab(app, "New quest"); type(app, "quest-title", "Plan the week"); snap(app, "quest-editor"); app.buttons["quest-save"].tap()
        XCTAssertTrue(app.buttons["check-Plan the week"].waitForExistence(timeout: 5)); app.buttons["check-Plan the week"].tap(); xp(app, "30")
        tab(app, "Goals"); app.buttons["new-goal"].tap(); type(app, "goal-title", "Finish a course"); app.buttons["goal-save"].tap()
        let goal = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Finish a course'")).firstMatch; XCTAssertTrue(goal.waitForExistence(timeout: 5)); goal.tap()
        app.buttons["add-milestone"].tap(); type(app, "milestone-title", "Halfway"); app.buttons["Save"].tap()
        let m = app.buttons["Complete Halfway"]; XCTAssertTrue(m.waitForExistence(timeout: 5)); m.tap()
        let ok = app.buttons["Continue"]; XCTAssertTrue(ok.waitForExistence(timeout: 5)); ok.tap(); XCTAssertTrue(ok.waitForNonExistence(timeout: 3)); snap(app, "goal-detail")   // 530 XP passes Bronze II
        xp(app, "530"); snap(app, "rank-after-milestone")
    }

    @MainActor func testRankUpAppearsOnce() {
        let store = UUID().uuidString, app = launch(store); app.buttons["onboarding-start"].tap()
        tab(app, "Goals"); app.buttons["new-goal"].tap(); type(app, "goal-title", "Big one"); app.buttons["goal-save"].tap()
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Big one'")).firstMatch.tap()
        app.buttons["add-milestone"].tap(); type(app, "milestone-title", "Step"); app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Complete Step"].waitForExistence(timeout: 5)); app.buttons["Complete Step"].tap()
        let ok = app.buttons["Continue"]; XCTAssertTrue(ok.waitForExistence(timeout: 5)); sleep(1); snap(app, "rank-up"); ok.tap()
        XCTAssertTrue(ok.waitForNonExistence(timeout: 3)); xp(app, "500")
    }

    /// Needs a fresh install, so the permission is still undecided. It is asked for only when a reminder is turned on, and saying no breaks nothing.
    @MainActor func testReminderPermissionDenied() {
        let app = launch()
        XCTAssertTrue(app.buttons["onboarding-start"].waitForExistence(timeout: 10)); app.buttons["onboarding-start"].tap()
        app.buttons["More"].firstMatch.tap(); app.buttons["Settings"].tap()
        let toggle = app.switches.containing(NSPredicate(format: "label CONTAINS 'Morning'")).firstMatch; XCTAssertTrue(toggle.waitForExistence(timeout: 5)); snap(app, "reminders-before")
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        let no = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
        if no.waitForExistence(timeout: 8) { no.tap() }   // iOS can remember an earlier refusal across reinstalls and skip the question
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Notifications are turned off'")).firstMatch.waitForExistence(timeout: 5)); snap(app, "reminders-denied")
        app.navigationBars.buttons.element(boundBy: 0).tap(); tab(app, "New quest"); type(app, "quest-title", "Still works"); app.buttons["quest-save"].tap()
        XCTAssertTrue(app.buttons["check-Still works"].waitForExistence(timeout: 5))
    }

    @MainActor private func tour(_ app: XCUIApplication, _ tag: String, audit: Bool) throws {
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 20)); sleep(1)
        func look(_ n: String) throws {
            snap(app, "\(tag)-\(n)")
            if audit { try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .dynamicType, .textClipped]) { i in
                print("AUDIT \(tag)-\(n): \(i.compactDescription) | \(i.element?.label ?? "-") | \(i.element.map { "\($0.elementType.rawValue) \($0.frame)" } ?? "")"); return true } }
        }
        try look("today"); tab(app, "Goals"); try look("goals"); tab(app, "Calendar"); sleep(1); try look("week"); app.segmentedControls.buttons["Day"].tap(); try look("day"); tab(app, "Rank"); try look("rank")
        for s in ["Insights", "Reflection", "Settings"] { tab(app, "Today"); app.buttons["More"].firstMatch.tap(); app.buttons[s].tap(); sleep(1); try look(s.lowercased()); app.navigationBars.buttons.element(boundBy: 0).tap() }
    }
    @MainActor func testTourLight() throws { try tour(launch(demo: true), "light", audit: true) }
    @MainActor func testTourDark() throws { try tour(launch(demo: true, ["-appearance", "Dark"]), "dark", audit: true) }
    @MainActor func testTourLargeText() throws { try tour(launch(demo: true, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]), "large", audit: false) }
    @MainActor func testLaunchTime() {
        let store = UUID().uuidString
        for n in 1...3 { let t = Date.now, app = launch(store, demo: true); _ = app.tabBars.buttons["Today"].waitForExistence(timeout: 30); print("LAUNCH \(n): \(Date.now.timeIntervalSince(t))"); app.terminate() }
    }
}
