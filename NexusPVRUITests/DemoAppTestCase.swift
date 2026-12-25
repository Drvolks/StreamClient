//
//  DemoAppTestCase.swift
//  NexusPVRUITests
//
//  What the UI tests share: the app on its demo data, and how to get around it
//

import XCTest

#if !os(macOS)
/// Not on macOS: demo mode would replace the server saved there, and sync it
/// to the user's other devices.
@MainActor
class DemoAppTestCase: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func launch(_ arguments: String...) {
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
        app.launchArguments = ["--demo-mode", "--ui-testing"] + arguments
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(arguments.contains("--demo-tab") || row("guide-view").waitForExistence(timeout: 10), "The guide should open first")
    }

    // MARK: - Finding

    /// Whatever its type: SwiftUI rows change from one platform to the next.
    func row(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    func rows(_ prefix: String, containing text: String = "") -> XCUIElementQuery {
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
        return text.isEmpty ? rows : rows.matching(NSPredicate(format: "label CONTAINS[c] %@", text))
    }

    @discardableResult
    func expect(
        _ element: XCUIElement, _ message: String, timeout: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message, file: file, line: line)
        return element
    }

    func pause(_ duration: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(duration))
    }

    // MARK: - Getting around

    /// Selects `element`, after moving the focus to it on Apple TV.
    func activate(_ element: XCUIElement) {
        #if os(tvOS)
        focus(element)
        XCUIRemote.shared.press(.select)
        #else
        element.isHittable ? element.tap() : tapCenter(of: element)
        #endif
        pause(1)
    }

    /// Opens a page from the sidebar.
    func open(_ identifier: String) {
        #if os(tvOS)
        // Back opens the sidebar from a page, but leaves the app from the sidebar.
        if !isSidebarFocused { goBack() }
        #else
        // The closed sidebar stays in the hierarchy, out of the screen.
        activate(expect(row("nav-expand-button"), "Expected the sidebar button"))
        #endif
        activate(expect(row(identifier), "Expected '\(identifier)' in the sidebar"))
    }

    func openSettings(_ category: String) {
        open("tab-Settings")
        activate(expect(row("settings-category-\(category)"), "Settings should list the \(category) category"))
    }

    /// Closes a player, or the details of a program or recording.
    func goBack() {
        #if os(tvOS)
        XCUIRemote.shared.press(.menu)
        pause(1)
        #else
        for name in ["player-close-button", "Done"] where app.buttons[name].firstMatch.waitForExistence(timeout: 2) {
            return activate(app.buttons[name].firstMatch)
        }
        #endif
    }

    #if os(tvOS)
    var isSidebarFocused: Bool {
        let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
        return focused.exists && ["tab-", "recordings-filter-", "recordings-series-menu", "topic-keyword-"]
            .contains { focused.identifier.hasPrefix($0) }
    }

    /// Down the page, then up again.
    func focus(_ element: XCUIElement) {
        for direction in [XCUIRemote.Button.down, .up] {
            for _ in 0..<14 where !element.hasFocus {
                XCUIRemote.shared.press(direction)
                pause(0.3)
            }
        }
        XCTAssertTrue(element.hasFocus, "\(element) should be reachable with the remote")
    }
    #else
    /// Opens programs of the guide until the details offer `button`.
    func openGuideProgram(offering button: XCUIElement, latest: Bool) -> Bool {
        let screen = app.frame.insetBy(dx: 20, dy: 100)
        let cells = rows("guide-program-").allElementsBoundByIndex
        // Most cells reach beyond the screen: only those with their middle on it.
        let reachable = (latest ? cells.reversed() : cells).lazy.filter {
            screen.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY))
        }
        for cell in reachable.prefix(12) {
            tapCenter(of: cell)
            if button.waitForExistence(timeout: 2) { return true }
            goBack()
        }
        return false
    }

    private func tapCenter(of element: XCUIElement) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    #endif
}
#endif
