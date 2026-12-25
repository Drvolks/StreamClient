//
//  RecordingsUITests.swift
//  NexusPVRUITests
//
//  Recordings and downloads
//

import XCTest

#if !os(macOS)
final class RecordingsUITests: DemoAppTestCase {
    func testCompletedRecordingsShowDemoFixtures() {
        launch()
        open("recordings-filter-Completed")
        expect(rows("recording-row-").firstMatch, "The demo has completed recordings")
    }

    func testSchedulingFromGuideAppearsInScheduledRecordings() {
        launch()
        let record = row("record-button")
        #if os(tvOS)
        // From what is on now to what comes next.
        open("tab-Guide")
        XCUIRemote.shared.press(.right)
        pause(0.5)
        XCUIRemote.shared.press(.select)
        expect(record, "A program to come should offer recording")
        #else
        expect(rows("guide-program-").firstMatch, "Expected programs in the guide")
        XCTAssertTrue(openGuideProgram(offering: record, latest: true), "A program to come should offer recording")
        #endif
        let program = row("program-detail-name").label
        XCTAssertFalse(program.isEmpty)
        activate(record)
        expect(row("cancel-recording-button"), "A scheduled program should offer to cancel")
        goBack()

        open("recordings-filter-Scheduled")
        let scheduled = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", program)).firstMatch
        #if os(iOS)
        // The list only holds the rows near the screen.
        for _ in 0..<4 where !scheduled.waitForExistence(timeout: 2) { app.swipeUp() }
        #endif
        expect(scheduled, "'\(program)' should be among the scheduled recordings")
    }

    #if os(tvOS)
    func testRecordingsCompletedEmptyReturnsFocusToSidebar() { checkEmpty("completed", from: "recordings-filter-Completed") }
    func testRecordingsScheduledEmptyReturnsFocusToSidebar() { checkEmpty("scheduled", from: "recordings-filter-Scheduled") }

    func testRecordingsSeriesEmptyReturnsFocusToSidebar() {
        launch("--ui-testing-empty-series-recordings")
        open("recordings-series-menu")
        XCTAssertEqual(rows("recording-row-").count, 0)
        goBack()
        XCTAssertTrue(isSidebarFocused, "Back should return to the sidebar")
    }

    private func checkEmpty(_ kind: String, from sidebarItem: String) {
        launch("--ui-testing-empty-\(kind)-recordings")
        open(sidebarItem)
        expect(app.staticTexts["No \(kind) recordings."].firstMatch, "The page should say that it is empty")
        XCTAssertEqual(rows("recording-row-").count, 0)
        goBack()
        XCTAssertTrue(row(sidebarItem).hasFocus, "Back should return to the sidebar, where it was")
    }
    #else
    /// The page has no stack of its own: without one around it there is no
    /// toolbar, hence no sidebar button and no way out.
    func testDownloadsTabOffersTheSidebarButton() {
        launch()
        open("tab-Downloads")
        expect(row("downloads-view"), "The downloads should open")
        open("tab-Settings")
        expect(row("settings-view"), "The sidebar should lead out of the downloads")
        XCTAssertFalse(row("downloads-view").exists)
    }
    #endif
}
#endif
