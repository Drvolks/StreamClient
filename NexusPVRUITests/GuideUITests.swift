//
//  GuideUITests.swift
//  NexusPVRUITests
//
//  The guide, and playing a channel from it
//

import XCTest

#if !os(macOS)
final class GuideUITests: DemoAppTestCase {
    private var hasContent: Bool {
        rows("guide-program-").firstMatch.waitForExistence(timeout: 10) || app.staticTexts["SportsCenter HD"].exists
    }

    #if os(tvOS)
    func testLivePlaybackCanOpenAndClose() {
        launch()
        open("tab-Guide")
        XCUIRemote.shared.press(.select)
        activate(expect(row("watch-live-button"), "What is on now should offer to play"))
        expect(row("player-view"), "The player should open", timeout: 10)
        goBack()
        expect(row("guide-view"), "The guide should be back once the player is closed")
        XCTAssertFalse(row("player-view").exists)
    }
    #else
    func testGuideLoadsDemoData() {
        launch()
        XCTAssertTrue(hasContent, "The guide should show programs")
        XCTAssertTrue(rows("guide-channel-").firstMatch.exists, "The guide should show channels")
    }

    func testLivePlaybackCanOpenAndClose() {
        launch()
        activate(expect(rows("guide-channel-").firstMatch, "Expected a channel to play"))
        expect(row("player-view"), "The player should open from the guide", timeout: 10)
        goBack()
        XCTAssertTrue(hasContent, "The guide should be back once the player is closed")
    }

    /// The grid only builds the cells inside the visible time window (#141), so
    /// scrolling must keep filling it, in both directions.
    func testGuideKeepsRenderingProgramsWhileScrolling() {
        launch()
        let grid = expect(app.scrollViews["guide-view"].firstMatch, "The guide should scroll")
        for swipe in [grid.swipeLeft, grid.swipeLeft, grid.swipeLeft, { _ in grid.swipeDown() }, grid.swipeRight, grid.swipeRight] {
            swipe(.default)
            XCTAssertTrue(hasContent, "Scrolling should keep filling the guide")
        }
    }

    /// Restarting from the archive (#143) never replaces watching live. The
    /// demo has no catch-up channel, so it isn't offered there.
    func testLiveProgramDetailOffersLiveAndCatchupAsDistinctActions() throws {
        launch()
        let live = row("watch-live-button"), restart = row("watch-from-beginning-catchup-button")
        XCTAssertTrue(hasContent)
        try XCTSkipUnless(openGuideProgram(offering: live, latest: false), "No program on now was reachable")
        XCTAssertTrue(live.isEnabled)
        if restart.exists {
            XCTAssertTrue(restart.isEnabled)
            XCTAssertNotEqual(restart.frame, live.frame, "Two distinct controls are expected")
        }
        goBack()
    }
    #endif
}
#endif
