//
//  TopicsUITests.swift
//  NexusPVRUITests
//
//  Topics and the calendar of their programs
//

import XCTest

#if !os(macOS)
final class TopicsUITests: DemoAppTestCase {
    func testTopicsCanAddKeywordAndRevealMatchingPrograms() {
        let topic = "Quantum"
        launch()
        openSettings("topics")
        let field = expect(row("keyword-text-field"), "Settings should offer to add a topic")
        activate(field)
        #if os(tvOS)
        app.typeText(topic + "\n")
        expect(row("settings-topic-\(topic)"), "The topic should be listed")
        goBack()
        #else
        field.typeText(topic)
        activate(expect(row("add-keyword-confirm"), "Expected a button to add the topic"))
        // The menu button is on the settings index.
        activate(expect(app.navigationBars.buttons.firstMatch, "Expected a way back"))
        #endif
        open("topic-keyword-\(topic)")
        expect(rows("topic-program-").firstMatch, "The demo has programs about '\(topic)'")
    }

    #if os(tvOS)
    func testTopicsEmptyReturnsFocusToSidebar() {
        let topic = "topic-keyword-__no_topic_matches__"
        launch("--ui-testing-empty-topics")
        open(topic)
        expect(app.staticTexts["No Matching Programs"].firstMatch, "The page should say that it is empty")
        XCTAssertEqual(rows("topic-program-").count, 0)
        goBack()
        XCTAssertTrue(row(topic).hasFocus, "Back should return to the sidebar, where it was")
    }
    #else
    func testCalendarIsReachableFromTopics() {
        launch()
        open("tab-Calendar")
        expect(row("calendar-view"), "The calendar should open")
    }
    #endif
}
#endif
