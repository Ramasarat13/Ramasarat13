import XCTest

/// Drives the Mac app on sample data (`-demoData`), mostly from the keyboard.
final class StrataMacUITests: XCTestCase {
    private var app: XCUIApplication!
    private var window: XCUIElement { app.windows.firstMatch }

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // Every flag takes a value: on the Mac a lone word in the arguments is opened as a file,
        // and an app launched to open a file does not open its usual window.
        app.launchArguments = ["-demoData", "YES", "-ApplePersistenceIgnoreState", "YES", "-mac.showInspector", "YES"]
        app.launch()
        app.activate()
        XCTAssertTrue(window.waitForExistence(timeout: 20), "No window. \(describeUI())")
        XCTAssertTrue(element("timeline").waitForExistence(timeout: 20), "No timeline. \(describeUI())")
    }

    /// What the test can see, for failure messages: the screen, and the first part of the element tree.
    private func describeUI() -> String {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "failure-screen"
        shot.lifetime = .keepAlways
        add(shot)
        let tree = app.debugDescription
        let text = XCTAttachment(string: tree)
        text.name = "failure-tree"
        text.lifetime = .keepAlways
        add(text)
        // Leave out the menu bar, which fills the first few thousand characters.
        var lines: [String] = []
        var inMenuBar = false
        for line in tree.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("MenuBar,") { inMenuBar = true; continue }
            if inMenuBar, trimmed.hasPrefix("Window") || trimmed.hasPrefix("Dialog") || trimmed.hasPrefix("Sheet") {
                inMenuBar = false
            }
            if !inMenuBar { lines.append(trimmed) }
        }
        let summary = "windows=\(app.windows.count) dialogs=\(app.dialogs.count) sheets=\(app.sheets.count) "
            + "state=\(app.state.rawValue)"
        return summary + " | " + String(lines.joined(separator: " | ").prefix(2500))
    }

    override func tearDown() {
        app.terminate()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func event(_ title: String) -> XCUIElement { element("event-\(title)") }

    private func reminder(_ title: String) -> XCUIElement { element("reminder-\(title)") }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Clicks an hour on the Day view that has nothing on it in the sample data.
    private func clickFreeSlot() -> Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        let busy: Set<Int> = [9, hour - 1, hour, hour + 1, hour + 2, hour + 3, hour + 4, hour + 5, hour + 6]
        for candidate in 0..<24 where !busy.contains(candidate) {
            let slot = element("slot-\(candidate)")
            if slot.exists && slot.isHittable {
                slot.click()
                return true
            }
        }
        return false
    }

    func testTimelineOpensOnToday() {
        XCTAssertTrue(element("day-today").waitForExistence(timeout: 10))
        XCTAssertTrue(event("Client call").waitForExistence(timeout: 5), describeUI())
        XCTAssertTrue(reminder("Renew passport").exists, "Overdue reminders sit on today")
        attachScreenshot("mac-timeline")
    }

    func testShortcutsPanelFromTheSidebarAndFromTheKeyboard() {
        let button = element("shortcutsButton")
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.click()
        XCTAssertTrue(element("shortcutsPanel").waitForExistence(timeout: 5))
        XCTAssertTrue(element("shortcut-newReminder").exists, describeUI())
        attachScreenshot("mac-shortcuts")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(element("shortcutsPanel").waitForNonExistence(timeout: 5))

        app.typeKey("/", modifierFlags: .command)
        XCTAssertTrue(element("shortcutsPanel").waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
    }

    func testArrowKeysSelectAndTheInspectorFollows() {
        // Clicking a row selects it; the arrows then move the selection.
        let meeting = event("Client call")
        XCTAssertTrue(meeting.waitForExistence(timeout: 10), describeUI())
        meeting.click()
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.upArrow, modifierFlags: [])
        XCTAssertTrue(element("inspector").waitForExistence(timeout: 5), "Selecting fills the details. \(describeUI())")
        XCTAssertFalse(element("inspector-empty").exists)
        attachScreenshot("mac-selection")

        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 5))
        attachScreenshot("mac-edit")
        app.typeKey(.escape, modifierFlags: [])
    }

    func testDetailLevelsFromTheKeyboard() {
        app.typeKey("0", modifierFlags: .command)
        sleep(1)
        attachScreenshot("mac-level-titles")
        app.typeKey("=", modifierFlags: .command)
        app.typeKey("=", modifierFlags: .command)
        app.typeKey("=", modifierFlags: .command)
        let timeline = element("timeline")
        XCTAssertTrue(timeline.waitForExistence(timeout: 5))
        XCTAssertEqual(timeline.value as? String, "Notes", describeUI())
        sleep(1)
        attachScreenshot("mac-level-notes")
        app.typeKey("-", modifierFlags: .command)
        app.typeKey("-", modifierFlags: .command)
        XCTAssertEqual(timeline.value as? String, "Times")
    }

    func testTimeSlotOffersEventOrReminder() {
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(element("dayScroll").waitForExistence(timeout: 5))
        attachScreenshot("mac-day")

        XCTAssertTrue(clickFreeSlot(), "No free hour was on screen")
        XCTAssertTrue(element("choose-reminder").waitForExistence(timeout: 10), "No chooser. \(describeUI())")
        XCTAssertTrue(element("choose-event").exists)
        attachScreenshot("mac-slot-chooser")

        // R picks Reminder, as the chooser's key caps show.
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 5))
        app.typeText("Pay rent")
        attachScreenshot("mac-reminder-editor")
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(reminder("Pay rent").waitForExistence(timeout: 10), describeUI())
        attachScreenshot("mac-day-after-reminder")
    }

    func testNewEventFromTheKeyboard() {
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 5))
        app.typeText("Pottery class")
        attachScreenshot("mac-event-editor")
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(event("Pottery class").waitForExistence(timeout: 10), describeUI())
    }

    func testRemindersView() {
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(reminder("Renew passport").waitForExistence(timeout: 10), describeUI())
        XCTAssertTrue(reminder("Read Designing Interfaces").exists, "Reminders without a date are listed here")
        attachScreenshot("mac-reminders")
    }
}
